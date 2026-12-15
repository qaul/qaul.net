//
//  BlePeripheral.swift
//  Runner
//
//  The peripheral role: our own qaul GATT server that other phones connect to.
//
import CoreBluetooth

/// One central connected to our server.
private class CentralLink {
    let central: CBCentral
    /// Holds frame to be sent when the queue has room. In practice it should only hold one frame as the engine holds the rest until frame sent, however a list so
    /// nothings lost if something changes down the line to send more than one at a time.
    var outbox = [Data]()
    var l2capChannel: CBL2CAPChannel?
    /// Bytes waiting for the L2CAP output stream. One buffer, as writes are continous.
    var l2capOutbox = [UInt8]()
    init(_ central: CBCentral) { self.central = central }
}

class BlePeripheral: NSObject {
    static let shared = BlePeripheral()

    private var manager: CBPeripheralManager!
    /// Our qaul ID, set by start(). Kept so we can publish once Bluetooth is on.
    private var qaulId: Data?
    private var msgChar: CBMutableCharacteristic?
    /// Our L2CAP channels PSM once iOS has published it. nil until then and PSM_CHAR reads answer -1 for no L2CAP.
    private var l2capPsm: CBL2CAPPSM?

    // These should be retrieved as constants from the protocol side
    private let serviceUuid  = CBUUID(string: "c7b64399-37d9-4c00-92a0-6d0a87346816")
    private let readCharUuid = CBUUID(string: "c7b64401-37d9-4c00-92a0-6d0a87346816")
    private let msgCharUuid  = CBUUID(string: "c7b64402-37d9-4c00-92a0-6d0a87346816")
    private let psmCharUuid  = CBUUID(string: "c7b64403-37d9-4c00-92a0-6d0a87346816")
    
    private var links = [UUID: CentralLink]()
    /// Centrals we dropped but that are still connected (we cant disconnect them). Their writes areignored until they
    /// unsubscribe, otherwise their pings would make the engine rebuild the link.
    private var dropped = Set<UUID>()
    private let role = UInt8(QAUL_BLE_PERIPHERAL)

    private override init() {
        super.init()
        manager = CBPeripheralManager(delegate: self, queue: nil)   // nil: means callbacks go on the main thread
    }

    /// Go on air with this qaul ID. If Bluetooth isn't on yet, then this happens in peripheralManagerDidUpdateState
    func start(qaulId: Data) {
        self.qaulId = qaulId
        if manager.state == .poweredOn { publish() }
    }

    /// Off air: stop advertising and remove the service.
    func stop() {
        qaulId = nil
        manager.stopAdvertising()
        manager.removeAllServices()
        msgChar = nil
        for link in links.values { closeL2cap(link) }
        links.removeAll()
        unpublishL2cap()
    }

    /// Unpublish ourselves as removeAllServices doesnt take the L2CAP channel down.
    private func unpublishL2cap() {
        if let psm = l2capPsm {
            manager.unpublishL2CAPChannel(psm)
            l2capPsm = nil
        }
    }

    /// Build the qaul service and add it. Advertising starts in didAdd delegate, once iOS has accepted it.
    private func publish() {
        guard let qaulId else { return }
        manager.removeAllServices()   // in case of a restart, so we never publish it twice

        // READ_CHAR: our qaul ID.
        let readChar = CBMutableCharacteristic(
            type: readCharUuid,
            properties: [.read],
            value: qaulId,
            permissions: [.readable])

        // MSG_CHAR: frames both ways. Linux centrals write with response every 20 frames
        // (their tracer), Android without, so allow both. value nil: it changes, so we handle it
        let msg = CBMutableCharacteristic(
            type: msgCharUuid,
            properties: [.write, .writeWithoutResponse, .notify],
            value: nil,
            permissions: [.writeable])
        msgChar = msg
        
        // PSM_CHAR: centrals read our L2CAP PSM here. value nil: its answered in didReceiveRead
        // a read before then just gets -1 (GATT only).
        let psm = CBMutableCharacteristic(
            type: psmCharUuid,
            properties: [.read],
            value: nil,
            permissions: [.readable])

        let service = CBMutableService(type: serviceUuid, primary: true)
        service.characteristics = [readChar, msg, psm]
        manager.add(service)

        unpublishL2cap()   // in case of a restart, so we never publish a second channel
        manager.publishL2CAPChannel(withEncryption: false)
    }

    /// the ID's first 5 bytes as base64, to that it can be stored safely as the advert's name string
    private func advertName(_ id: Data) -> String {
        let b64 = id.prefix(5).base64EncodedString()        // standard: 8 characters, the last is "=" as padding
              .replacingOccurrences(of: "+", with: "-")
              .replacingOccurrences(of: "/", with: "_")
              .replacingOccurrences(of: "=", with: "")         // 7 characters remain + q makes 8 again, fitting into advert
        return "q" + b64
    }
    
    /// A peripheral cant drop a central, so forget it and send nothing more. This is the same on other platforms.
    /// For now, the central stays connected until its own liveness timeout ends the link. 
    func disconnect(_ peer: UUID) {
        // Only a subscribed central (has a link) will get the unsubscribe that clears it again.
        if let link = links.removeValue(forKey: peer) {
            closeL2cap(link)   // we can close the l2cap channel, unlike the GATT connection
            dropped.insert(peer)
        }
    }

    /// Queue bytes for the L2CAP channel (already framed by the caller). Just dropped if theres no channel.
    func transmitL2cap(_ data: Data, to peer: UUID) {
        guard let link = links[peer], link.l2capChannel != nil else { return }
        link.l2capOutbox.append(contentsOf: data)
        drainL2cap(link)
    }

    /// Queue a frame for that central on MSG_CHAR.
    func transmit(_ value: Data, to peer: UUID) {
        guard let link = links[peer] else { return }
        link.outbox.append(value)
        _ = drain(link)
    }
    
    /// Send queued frames until iOS's queue is full. Returns false when full, peripheralManagerIsReady
    /// can call this again. Theres no "can send?" check like the central, rely on updateValue returning false
    private func drain(_ link: CentralLink) -> Bool {
        guard let msgChar else { return false }
        while let frame = link.outbox.first {
            guard manager.updateValue(frame, for: msgChar, onSubscribedCentrals: [link.central]) else {
                return false   // full: frame stays first in line
            }
            link.outbox.removeFirst()
            qaul_ble_frame_sent(address(link.central.identifier), role)
        }
        return true
    }

    private func address(_ id: UUID) -> QaulBleAddress {
        QaulBleAddress(bytes: id.uuid)
    }
}

extension BlePeripheral: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        NSLog("QAULBLE peripheral state \(peripheral.state.rawValue)")
        if peripheral.state == .poweredOn {
            publish()   // does nothing until start() has given us its qaul ID
        } else {
            l2capPsm = nil   // Bluetooth off takes the channel and every central with it, iOS sends no unsubscribe
            // so clean up and tell the engine here.
            for (id, link) in links {
                closeL2cap(link)
                qaul_ble_gone(address(id), role)
            }
            links.removeAll()
            dropped.removeAll()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didPublishL2CAPChannel PSM: CBL2CAPPSM, error: Error?) {
        if let error {
            NSLog("QAULBLE peripheral L2CAP publish failed: \(error)")   // PSM_CHAR then keeps answering -1
            return
        }
        l2capPsm = PSM
        NSLog("QAULBLE peripheral L2CAP published, PSM \(PSM)")
    }

    /// A central opened a channel to our PSM. Centrals open only after subscribing ,
    /// so the link should exist. If not then, let the channel close.
    func peripheralManager(_ peripheral: CBPeripheralManager, didOpen channel: CBL2CAPChannel?, error: Error?) {
        if let error {
            NSLog("QAULBLE peripheral L2CAP open error: \(error)")
            return
        }
        guard let channel else { return }
        guard let link = links[channel.peer.identifier] else {
            NSLog("QAULBLE peripheral L2CAP from \(channel.peer.identifier) without a link, closing")
            return
        }
        link.l2capChannel = channel
        guard let inputStream = channel.inputStream, let outputStream = channel.outputStream else { return }
        inputStream.delegate = self
        outputStream.delegate = self
        inputStream.schedule(in: .main, forMode: .common)   // .main: closeL2cap removes them from the same loop
        outputStream.schedule(in: .main, forMode: .common)
        inputStream.open()
        outputStream.open()
        NSLog("QAULBLE peripheral L2CAP open from \(channel.peer.identifier)")
        qaul_l2cap_up(address(channel.peer.identifier), role, true)
    }

    /// Reads of PSM_CHAR
    /// 4 bytes big-endian signed, -1 = no L2CAP.
    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard request.characteristic.uuid == psmCharUuid else {
            peripheral.respond(to: request, withResult: .readNotPermitted)
            return
        }
        var psm: Int32 = -1
        if let p = l2capPsm { psm = Int32(p) }
        // 4 bytes always fit one packet, so the offset is always 0 from an honest central, so we can ignore it.
        request.value = withUnsafeBytes(of: psm.bigEndian) { Data($0) }
        peripheral.respond(to: request, withResult: .success)
        NSLog("QAULBLE peripheral PSM_CHAR (\(psm)) read by \(request.central.identifier)")
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            NSLog("QAULBLE peripheral add service failed: \(error)")
            return
        }
        guard let qaulId else { return }
        // By using base64 to encode, and 5 bytes we fill the Ext ADV data to the max 31 byte length. Any more and it overflows and gets
        // placed in the second scan response instead, and the tx power replaces it in the ADV Data, which increases the
        // chance of failure if 2 packets are needed in order to identify a node.
        let name = advertName(qaulId)
        manager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [serviceUuid],
            CBAdvertisementDataLocalNameKey: name,
        ])
        NSLog("QAULBLE peripheral service added, advertising as \(name)")
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error {
            NSLog("QAULBLE peripheral advertising failed: \(error)")
        } else {
            NSLog("QAULBLE peripheral advertising")
        }
    }

    /// A central subscribed to the MSG CHARACTERISTIC: the link now counts as up
    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        guard characteristic.uuid == msgCharUuid else { return }
        NSLog("QAULBLE peripheral \(central.identifier) subscribed, max update \(central.maximumUpdateValueLength)")
        links[central.identifier] = CentralLink(central)
        // iOS actually already takes off the 3 byte ATT header, but the engine does too, so add it back.
        qaul_ble_subscribed(address(central.identifier), role, UInt32(central.maximumUpdateValueLength + 3))
    }

    /// A central unsubscribed, usually because it disconnected.
    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        guard characteristic.uuid == msgCharUuid else { return }
        NSLog("QAULBLE peripheral \(central.identifier) unsubscribed")
        if let link = links[central.identifier] { closeL2cap(link) }   // else the run loop keeps the streams alive
        links[central.identifier] = nil
        // The engine already forgot a dropped central, so no gone event. A later reconnect starts clean.
        if dropped.remove(central.identifier) != nil { return }
        qaul_ble_gone(address(central.identifier), role)
    }

    /// Writes to MSG CHARACTERISTIC: Can come before the subscribe: Android writes SEND_ID first.
    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            guard request.characteristic.uuid == msgCharUuid, let value = request.value,
                  !dropped.contains(request.central.identifier) else { continue }
            value.withUnsafeBytes { raw in
                qaul_ble_frame_received(address(request.central.identifier), role,
                                        raw.bindMemory(to: UInt8.self).baseAddress, UInt32(raw.count))
            }
        }
        // ios rule: one respond per callback, with the first request. I believe needed to answer writes with response, otherwise does nothing.
        if let first = requests.first {
            peripheral.respond(to: first, withResult: .success)
        }
    }

    /// updateValue returned false earlier (queue full) but now theres room again. The queue is shared by
    /// all centrals and iOS doesnt say whose turn it is, so drain them all until it fills up again. In theory one could optimise here to have prio?
    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        for link in links.values {
            if !drain(link) { break }
        }
    }
}

// Same stream handling as BleCentral's. TODO: move both into one shared class once Rust is wired in.
extension BlePeripheral: StreamDelegate {
    func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
        // Theres one delegate for every link's streams, so first find whose stream this is 
        guard let link = links.values.first(where: {
            $0.l2capChannel?.inputStream === aStream || $0.l2capChannel?.outputStream === aStream
        }) else { return }

        switch eventCode {
        case .openCompleted:
            NSLog("QAULBLE peripheral L2CAP \(aStream is InputStream ? "input" : "output") stream open from \(link.central.identifier)")
        case .hasBytesAvailable:
            readL2cap(link)
        case .hasSpaceAvailable:
            drainL2cap(link)
        case .errorOccurred, .endEncountered:
            NSLog("QAULBLE peripheral L2CAP from \(link.central.identifier) closed: \(String(describing: aStream.streamError))")
            closeL2cap(link)   // GATT carries on solo
        default:
            break
        }
    }

    /// Read until empty. Chunks are any size: half a frame or several, the Rust framer sorts that out.
    private func readL2cap(_ link: CentralLink) {
        guard let input = link.l2capChannel?.inputStream else { return }
        var buf = [UInt8](repeating: 0, count: 4096)
        while input.hasBytesAvailable {
            let n = input.read(&buf, maxLength: buf.count)
            if n <= 0 { break }   // 0 = end, -1 = error
            qaul_l2cap_frame_received(address(link.central.identifier), role, buf, UInt32(n))   // Rust copies the first n
        }
    }

    /// Write while the stream has room. write() may take less than offered, so only remove what it took
    /// the rest goes on the next .hasSpaceAvailable.
    private func drainL2cap(_ link: CentralLink) {
        guard let output = link.l2capChannel?.outputStream else { return }
        while !link.l2capOutbox.isEmpty && output.hasSpaceAvailable {
            let n = output.write(link.l2capOutbox, maxLength: link.l2capOutbox.count)   // Swift passes the array as a pointer
            if n <= 0 { break }   // error: its event follows
            link.l2capOutbox.removeFirst(n)
        }
    }

    /// Close both streams and take them off the run loop to fully end them.
    private func closeL2cap(_ link: CentralLink) {
        guard let channel = link.l2capChannel else { return }
        let streams: [Stream?] = [channel.inputStream, channel.outputStream]
        for stream in streams {
            stream?.close()
            stream?.remove(from: .main, forMode: .common)
            stream?.delegate = nil
        }
        link.l2capChannel = nil
        link.l2capOutbox.removeAll()
        qaul_l2cap_up(address(link.central.identifier), role, false)   // large messages back to GATT
    }
}
