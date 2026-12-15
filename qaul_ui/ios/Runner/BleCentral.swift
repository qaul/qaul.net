//
//  BleCentral.swift
//  Runner
//
//
import CoreBluetooth

private class Link {
    var peripheral: CBPeripheral
    var msgChar: CBCharacteristic?
    /// The peer's PSM from PSM_CHAR, held until our MSG subscribe is done and then opened.
    var l2capPsm: CBL2CAPPSM?
    var l2capChannel: CBL2CAPChannel?
    /// Bytes waiting for the L2CAP output stream. One buffer, as writes are continous.
    var l2capOutbox = [UInt8]()
    var outbox = [Data]()
    init(_ peripheral: CBPeripheral) {self.peripheral = peripheral}
}

class BleCentral: NSObject {
    static let shared = BleCentral()
    
    private var centralManager: CBCentralManager!
    private var discoveredPeripherals = [UUID: CBPeripheral]()
    private var pendingConnect: UUID?   // connect in flight, until subscribed / failed / gone
    private let serviceUuid = CBUUID(string: "c7b64399-37d9-4c00-92a0-6d0a87346816")
    private let readCharUuid = CBUUID(string: "c7b64401-37d9-4c00-92a0-6d0a87346816")
    private let msgCharUuid  = CBUUID(string: "c7b64402-37d9-4c00-92a0-6d0a87346816")
    private let psmCharUuid = CBUUID(string: "c7b64403-37d9-4c00-92a0-6d0a87346816")
    private let tracerCharUuid = CBUUID(string: "c7b64404-37d9-4c00-92a0-6d0a87346816")

    private var links = [UUID : Link]()

    private override init() {
            super.init()
            NSLog("QAULBLE init")
            centralManager = CBCentralManager(delegate: self, queue: nil)
            NSLog("QAULBLE manager created, state \(centralManager.state.rawValue)")
        }
    
    func start() {
        startScan()
    }
    
    func stop() {
        centralManager.stopScan()
    }
    
    func startScan() {
        centralManager.scanForPeripherals(withServices: [serviceUuid],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }
    
    func connect(_ peer: UUID) {
        guard pendingConnect == nil,
              let p = discoveredPeripherals[peer] else {
            qaul_ble_connect_failed(address(peer), UInt8(QAUL_BLE_CENTRAL))   // busy or never seen: the engine must hear back
            return
        }
        pendingConnect = peer
        centralManager.connect(p, options: nil)
        // ios never gives up on a connect by itself, set the 15s timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            guard let self, self.pendingConnect == peer else { return }   // already finished
            NSLog("QAULBLE connect to \(peer) timed out")
            self.pendingConnect = nil
            self.centralManager.cancelPeripheralConnection(p)
            qaul_ble_connect_failed(address(peer), UInt8(QAUL_BLE_CENTRAL))
        }
     }
    
    func disconnect(_ peer: UUID) {
        if let p = discoveredPeripherals[peer] { centralManager.cancelPeripheralConnection(p) }
    }
    
    // Queue a frame for MSG_CHAR. Frames leave in order, nothing is dropped while iOS is busy it just waits.
    func transmit(_ value: Data, to peer: UUID) {
        guard let link = links[peer] else { return }
        link.outbox.append(value)
        drain(link)
    }

    // Send queued frames while iOS has room. When it fills up, peripheralIsReady calls this again.
    private func drain(_ link: Link) {
        guard let msgChar = link.msgChar else { return }   // not discovered yet
           while !link.outbox.isEmpty && link.peripheral.canSendWriteWithoutResponse {
               let frame = link.outbox.removeFirst()
               link.peripheral.writeValue(frame, for: msgChar, type: .withoutResponse)
               qaul_ble_frame_sent(address(link.peripheral.identifier), UInt8(QAUL_BLE_CENTRAL))
           }
    }

    /// Queue bytes for the L2CAP channel (already framed by the caller). Just dropped if theres no channel.
    func transmitL2cap(_ data: Data, to peer: UUID) {
        guard let link = links[peer], link.l2capChannel != nil else { return }
        link.l2capOutbox.append(contentsOf: data)
        drainL2cap(link)
    }

    /// Open the L2CAP channel once we have the PSM and MSG is subscribed, whichever arrives last.
    /// ALways after the subscribe, so the peripheral already has a link to attach the channel to.
    private func openL2capIfReady(_ peer: UUID) {
        guard let link = links[peer], let psm = link.l2capPsm,
              link.msgChar?.isNotifying == true, link.l2capChannel == nil else { return }
        link.l2capPsm = nil   // open once
        link.peripheral.openL2CAPChannel(psm)
    }
    
    private func address(_ id: UUID) -> QaulBleAddress {
        QaulBleAddress(bytes: id.uuid)
    }
}

extension BleCentral: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        NSLog("QAULBLE state \(central.state.rawValue)")
        print("Bluetooth state: \(central.state.rawValue)")
        switch central.state {
        case .poweredOn:
            qaul_ble_powered(true)
            print("Bluetooth on")
        case .poweredOff:
               // Alert user to turn on Bluetooth
            qaul_ble_powered(false)
        case .resetting:
            // Wait for next statew update and consider logging interruption of Bluetooth service
            qaul_ble_powered(false)
        case .unauthorized:
            // Alert user to enable Bluetooth permission in app Settings
            qaul_ble_powered(false)
        default:
            break
        }
         /*
            case .unsupported:
                // Alert user their device does not support Bluetooth and app will not work as expected
            case .unknown:
               // Wait for next state update */
    }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        self.discoveredPeripherals[peripheral.identifier] = peripheral // only saves peripheral for now, needs wrapper to include rssi, adv data etc
        
        // Read qaul id from advert
        if let data = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
           data.count >= 2, data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xFF {
            // Android / Linux: the prefix is in the manufacturer data
            let prefix = Data(data.dropFirst(2).prefix(5))
            prefix.withUnsafeBytes { raw in
                qaul_ble_advert(address(peripheral.identifier),
                                raw.bindMemory(to: UInt8.self).baseAddress,
                                UInt32(raw.count),
                                Int16(truncating: RSSI))
            }
        }
        else if let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String {
            // iPhone: the prefix is in the name, give to Rust to decode it
            let bytes = Array(name.utf8)
            bytes.withUnsafeBufferPointer { buf in
                qaul_ble_advert_name(address(peripheral.identifier),
                                buf.baseAddress,
                                UInt32(buf.count),
                                Int16(truncating: RSSI))
            }
        }
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        NSLog("QAULBLE connected to \(peripheral.identifier)")
        // Successfully connected. Store reference to peripheral if not already done.
        self.links[peripheral.identifier] = Link(peripheral)
        peripheral.delegate = self
        peripheral.discoverServices([serviceUuid])
    }
    
    // Failed to connect
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if pendingConnect == peripheral.identifier { pendingConnect = nil }
        qaul_ble_connect_failed(address(peripheral.identifier), UInt8(QAUL_BLE_CENTRAL))
        NSLog("QAULBLE connect failed \(String(describing: error))")
        // Handle error
    }
    
    // Disconnect response
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if pendingConnect == peripheral.identifier { pendingConnect = nil }
        if let link = links[peripheral.identifier] { closeL2cap(link) }   // else the run loop keeps the streams alive
        self.links[peripheral.identifier] = nil
        qaul_ble_gone(address(peripheral.identifier), UInt8(QAUL_BLE_CENTRAL))
        // error is nil only when we cancelled the connection ourselves
        NSLog("QAULBLE disconnected \(peripheral.identifier), reason: \(String(describing: error))")
    }
}



extension BleCentral: CBPeripheralDelegate {
    //discovery succeeded
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error {
            NSLog("QAULBLE service discovery error: \(error)")
            return
        }
        guard let service = peripheral.services?.first(where: { $0.uuid == serviceUuid }) else { return }
        peripheral.discoverCharacteristics([readCharUuid, msgCharUuid, tracerCharUuid, psmCharUuid], for: service)
    }
    
    // char discovrered
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error = error {
            NSLog("QAULBLE characteristic discovery error: \(error)")
            return
        }
        guard let characteristics = service.characteristics else {
            return
        }
        // setup relevant chars
        var tracerChar: CBCharacteristic?
        for char in characteristics {
            NSLog("QAULBLE char \(char.uuid)")
            if char.uuid == readCharUuid {
                peripheral.readValue(for: char) // read qaul id
            }
            else if char.uuid == msgCharUuid {
                links[peripheral.identifier]?.msgChar = char
            }
            else if char.uuid == tracerCharUuid {
                tracerChar = char
            }
            else if char.uuid == psmCharUuid {
                peripheral.readValue(for: char) // read psm
            }
        }
        
        if let tracerChar {
            peripheral.setNotifyValue(true, for: tracerChar)   // Linux peer: tracer HAS to be first, MSG then only in the callback
        } else if let msgChar = links[peripheral.identifier]?.msgChar {
            peripheral.setNotifyValue(true, for: msgChar)      // Android peer: no tracer exists so MSG now is fine
        }
        
    }
    
    // Successfully subscribed to or unsubscribed from notifications/indications on a characteristic
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == tracerCharUuid { // If tracer subscribe succeeded now we can do MSG
            if let error { NSLog("QAULBLE tracer subscribe failed, running untraced: \(error)") }
            else if !characteristic.isNotifying { return }   // unsubscribed: dont resubscribe MSG
            if let msgChar = links[peripheral.identifier]?.msgChar {
                peripheral.setNotifyValue(true, for: msgChar)
            }
            return
        }
        
        if let error = error {
            NSLog("QAULBLE notify error \(characteristic.uuid): \(error)")
            if pendingConnect == peripheral.identifier {
                pendingConnect = nil
                centralManager.cancelPeripheralConnection(peripheral)
                qaul_ble_connect_failed(address(peripheral.identifier), UInt8(QAUL_BLE_CENTRAL))
            }
            return
        }
        
        guard characteristic.uuid == msgCharUuid, characteristic.isNotifying else { return }
        if pendingConnect == peripheral.identifier { pendingConnect = nil }
        
        let mtu = peripheral.maximumWriteValueLength(for: .withoutResponse) + 3 // this function alreayd provides mtu - 3 for att header, but so does the ble engine, so we add it back here
        qaul_ble_subscribed(address(peripheral.identifier), UInt8(QAUL_BLE_CENTRAL), UInt32(mtu))
        openL2capIfReady(peripheral.identifier) // for the order: if we already have the psm and are now fully subscribed
        
        NSLog("QAULBLE notifying \(characteristic.isNotifying) on \(characteristic.uuid)")
        NSLog("QAULBLE mtu: \(mtu)")
    }

    // READ_CHAR's read result and every MSG_CHAR notification arrive here
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error = error {
            NSLog("QAULBLE value error \(characteristic.uuid): \(error)")
            return
        }
        guard let value = characteristic.value else {
            return
        }
        if characteristic.uuid == psmCharUuid {
            var psm: Int32 = -1
            if value.count >= 4 {
                psm = value.prefix(4).reduce(0) { $0 << 8 | Int32($1) }
            }
            guard psm > 0, let l2capPsm = CBL2CAPPSM(exactly: psm) else {
                NSLog("QAULBLE \(peripheral.identifier) no L2CAP (PSM: \(psm)), staying on GATT")
                return
            }
            links[peripheral.identifier]?.l2capPsm = l2capPsm
            openL2capIfReady(peripheral.identifier)
            return
        }
        let addr = address(peripheral.identifier)
        value.withUnsafeBytes { raw in
            let ptr = raw.bindMemory(to: UInt8.self).baseAddress
            if characteristic.uuid == readCharUuid {
                qaul_ble_peer_id_read(addr, UInt8(QAUL_BLE_CENTRAL), ptr, UInt32(raw.count))
            } else if characteristic.uuid == msgCharUuid {
                qaul_ble_frame_received(addr, UInt8(QAUL_BLE_CENTRAL), ptr, UInt32(raw.count))
            }
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didOpen channel: CBL2CAPChannel?, error: Error?) {
        if let error = error {
            NSLog("QAULBLE open L2CAP channel error: \(error)")
            return
        }
        guard let channel, let link = links[peripheral.identifier] else { return }   // link gone: let the channel close
        link.l2capChannel = channel
        
        guard let inputStream = channel.inputStream else {
            return
        }
        guard let outputStream = channel.outputStream else {
            return
        }
        inputStream.delegate = self
        outputStream.delegate = self
        inputStream.schedule(in: .main, forMode: .common)   // .main: closeL2cap removes them from the same loop
        outputStream.schedule(in: .main, forMode: .common)
        inputStream.open()
        outputStream.open()
        NSLog("QAULBLE L2CAP open to \(peripheral.identifier), PSM \(channel.psm)")
        qaul_l2cap_up(address(peripheral.identifier), UInt8(QAUL_BLE_CENTRAL), true)
    }
    
    // iOS has room for more writes without response again
    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        if let link = links[peripheral.identifier] { drain(link) }
    }
}

extension BleCentral: StreamDelegate {
    func stream(_ aStream: Stream, handle eventCode: Stream.Event) {
        // Theres one delegate for every link's streams, so first find whose stream this is 
        guard let link = links.values.first(where: {
            $0.l2capChannel?.inputStream === aStream || $0.l2capChannel?.outputStream === aStream
        }) else { return }

        switch eventCode {
        case .openCompleted:
            NSLog("QAULBLE L2CAP \(aStream is InputStream ? "input" : "output") stream open to \(link.peripheral.identifier)")
        case .hasBytesAvailable:
            readL2cap(link)
        case .hasSpaceAvailable:
            drainL2cap(link)
        case .errorOccurred, .endEncountered:
            NSLog("QAULBLE L2CAP to \(link.peripheral.identifier) closed: \(String(describing: aStream.streamError))")
            closeL2cap(link)   // GATT carries on solo
        default:
            break
        }
    }

    /// Read until empty. Chunks are any size: half a frame or several, the Rust framer sorts that out.
    private func readL2cap(_ link: Link) {
        guard let input = link.l2capChannel?.inputStream else { return }
        var buf = [UInt8](repeating: 0, count: 4096)
        while input.hasBytesAvailable {
            let n = input.read(&buf, maxLength: buf.count)
            if n <= 0 { break }   // 0 = end, -1 = error
            qaul_l2cap_frame_received(address(link.peripheral.identifier), UInt8(QAUL_BLE_CENTRAL), buf, UInt32(n))   // Rust copies the first n
        }
    }

    /// Write while the stream has room. write() can take less than offered, so only remove what it took
    /// the rest goes on the next .hasSpaceAvailable.
    private func drainL2cap(_ link: Link) {
        guard let output = link.l2capChannel?.outputStream else { return }
        while !link.l2capOutbox.isEmpty && output.hasSpaceAvailable {
            let n = output.write(link.l2capOutbox, maxLength: link.l2capOutbox.count)   // Swift passes the array as a pointer
            if n <= 0 { break }   // error: its event follows
            link.l2capOutbox.removeFirst(n)
        }
    }

    /// Close both streams and take them off the run loop to fully end them.
    private func closeL2cap(_ link: Link) {
        guard let channel = link.l2capChannel else { return }
        let streams: [Stream?] = [channel.inputStream, channel.outputStream]
        for stream in streams {
            stream?.close()
            stream?.remove(from: .main, forMode: .common)
            stream?.delegate = nil
        }
        link.l2capChannel = nil
        link.l2capOutbox.removeAll()
        qaul_l2cap_up(address(link.peripheral.identifier), UInt8(QAUL_BLE_CENTRAL), false)   // large messages back to GATT
    }
}
