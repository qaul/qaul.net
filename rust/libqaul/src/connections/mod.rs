// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! # Qaul Connections Modules
//!
//! The modules define how and where to connect to network interfaces.

pub mod ble;
pub mod events;
pub mod internet;
pub mod lan;
pub mod transport;

use std::collections::HashMap;
use std::sync::RwLock;

use libp2p::{Multiaddr, PeerId};
use prost::Message;
use serde::{Deserialize, Serialize};

use crate::node::Node;
use crate::rpc::Rpc;
use crate::storage::configuration::Configuration;
use crate::storage::configuration::InternetPeer;
use ble::{Ble, BleTransport};
use internet::Internet;
use lan::Lan;
pub use transport::{Transport, TransportStatus};

/// Import protobuf message definition
pub use qaul_proto::qaul_rpc_connections as proto;
pub use qaul_proto::qaul_rpc_transports as transports_proto;

/// enum with all connection modules
#[derive(Serialize, Deserialize, Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
#[repr(i32)]
pub enum ConnectionModule {
    /// This is a local user and does not need
    /// any further routing.
    Local,
    /// Lan module, for all kind of lan connections,
    /// neighbour nodes are found over mdns.
    Lan,
    /// Connect statically to remote nodes.
    Internet,
    /// Bluetooth Low Energy on the 1 Mbps physical layer.
    /// For now, we using this as default until we're able to differentiate
    /// between both forms of Ble from the physical later
    Ble1m,
    /// Bluetooth Low Energy on the Coded physical layer
    BleCoded,
    /// no connection module known for this
    None,
}

impl ConnectionModule {
    /// String value of the enum field names used in the ProtoBuf definition.
    ///
    /// The values are not transformed in any way and thus are considered stable
    /// (if the ProtoBuf definition does not change) and safe for programmatic use.
    #[allow(dead_code)]
    pub fn as_str_name(&self) -> &'static str {
        match self {
            ConnectionModule::None => "NONE",
            ConnectionModule::Lan => "LAN",
            ConnectionModule::Internet => "INTERNET",
            ConnectionModule::Ble1m | ConnectionModule::BleCoded => "BLE",
            ConnectionModule::Local => "LOCAL",
        }
    }

    pub fn as_int(&self) -> i32 {
        match self {
            ConnectionModule::None => 0,
            ConnectionModule::Lan => 1,
            ConnectionModule::Internet => 2,
            ConnectionModule::Ble1m | ConnectionModule::BleCoded => 3,
            ConnectionModule::Local => 4,
        }
    }

    pub fn is_ble(&self) -> bool {
        matches!(&self, ConnectionModule::Ble1m) | matches!(&self, ConnectionModule::BleCoded)
    }
}

/// Instance-based connections state owning all connection sub-states.
/// Replaces the per-module global statics for multi-instance use.
pub struct ConnectionsState {
    /// Internet connections state.
    pub internet: internet::InternetState,
    /// BLE module state.
    pub ble: ble::BleModuleState,
    /// Consecutive ping failures per neighbour, shared by LAN and Internet.
    pub ping_failures: PingFailureTracker,
    /// If QUIC is allowed (only ever false on iOS when the app is in the background)
    pub quic_enabled: std::sync::atomic::AtomicBool,
}

impl ConnectionsState {
    /// Create a new empty ConnectionsState.
    pub fn new() -> Self {
        Self {
            internet: internet::InternetState::new(),
            ble: ble::BleModuleState::new(),
            quic_enabled: std::sync::atomic::AtomicBool::new(true),
            ping_failures: PingFailureTracker::new(),
        }
    }
}

/// Consecutive reported ping failures per neighbour, per transport.
pub struct PingFailureTracker {
    failures: RwLock<HashMap<(ConnectionModule, PeerId), u32>>,
}

impl PingFailureTracker {
    /// Create an empty tracker.
    pub fn new() -> Self {
        Self {
            failures: std::sync::RwLock::new(std::collections::HashMap::new()),
        }
    }

    /// Record one reported failure.
    pub fn record_failure(&self, module: ConnectionModule, peer: PeerId, threshold: u32) -> bool {
        if threshold == 0 {
            return false;
        }
        let mut failures = self.failures.write().unwrap();
        let count = failures.entry((module, peer)).or_insert(0);
        *count += 1;
        if *count >= threshold {
            failures.remove(&(module, peer));
            return true;
        }
        false
    }

    /// Drop any count held for this neighbour.
    pub fn forget(&self, module: ConnectionModule, peer: PeerId) {
        self.failures.write().unwrap().remove(&(module, peer));
    }
}

/// Connections Module - wrapper for instance-based connection management
///
/// This struct wraps all connection-related state for a single libqaul instance.
/// The actual swarms and connection states are managed internally.
pub struct ConnectionsModule {
    /// Whether connections have been initialized
    initialized: bool,
}

impl ConnectionsModule {
    /// Create a new ConnectionsModule (instance-based)
    pub fn new() -> Self {
        Self { initialized: false }
    }

    /// Check if connections are initialized
    pub fn is_initialized(&self) -> bool {
        self.initialized
    }

    /// Mark as initialized (called after swarms are created)
    pub fn set_initialized(&mut self) {
        self.initialized = true;
    }
}

impl Default for ConnectionsModule {
    fn default() -> Self {
        Self::new()
    }
}

impl ConnectionModule {
    pub fn from_transport_id(id: &str) -> Self {
        match id {
            "lan" => ConnectionModule::Lan,
            "internet" => ConnectionModule::Internet,
            "ble" => ConnectionModule::Ble1m,
            "ble_coded" => ConnectionModule::BleCoded,
            _ => ConnectionModule::None,
        }
    }
}

/// Registry of all transports, queryable by id.
///
/// Provides a uniform interface for toggling transports and querying their
/// status without knowing the concrete type.
pub struct TransportRegistry {
    entries: Vec<transport::TransportInfo>,
}

impl TransportRegistry {
    pub fn new() -> Self {
        Self {
            entries: Vec::new(),
        }
    }

    /// Snapshot the current state of a transport into the registry.
    pub fn register(&mut self, t: &dyn Transport) {
        // Remove stale entry for this id if any.
        self.entries.retain(|e| e.id != t.id());
        self.entries.push(transport::TransportInfo {
            id: t.id(),
            label: t.label(),
            module: t.module(),
            status: t.status().clone(),
            capabilities: t.capabilities(),
        });
    }

    /// Refresh the status of a transport already in the registry.
    pub fn update_status(&mut self, t: &dyn Transport) {
        if let Some(entry) = self.entries.iter_mut().find(|e| e.id == t.id()) {
            entry.status = t.status().clone();
        }
    }

    pub fn get(&self, id: &str) -> Option<&transport::TransportInfo> {
        self.entries.iter().find(|e| e.id == id)
    }

    pub fn iter(&self) -> impl Iterator<Item = &transport::TransportInfo> {
        self.entries.iter()
    }
}

/// Collection of all connections of libqaul
/// each collection is a libp2p swarm
pub struct Connections {
    pub lan: Option<Lan>,
    pub internet: Option<Internet>,
}

impl Connections {
    /// initialize connections
    pub async fn init(state: &crate::QaulState) -> Connections {
        // get node keys
        let node_keys = Node::get_keys(state);

        // initialize Lan module
        let lan = Lan::init(state, &node_keys).await;

        // initialize Internet overlay module
        let internet = Internet::init(state, &node_keys).await;

        // initialize BLE  module
        Ble::init(state).await;

        let conn = Connections {
            lan: Some(lan),
            internet: Some(internet),
        };

        conn
    }

    /// Process incoming RPC request messages
    pub fn rpc(
        state: &crate::QaulState,
        data: Vec<u8>,
        internet_opt: Option<&mut Internet>,
        request_id: String,
    ) {
        match proto::Connections::decode(&data[..]) {
            Ok(connections) => {
                match connections.message {
                    Some(proto::connections::Message::InternetNodesRequest(
                        _internet_nodes_request,
                    )) => {
                        Self::rpc_send_node_list(state, proto::Info::Request, request_id);
                    }
                    Some(proto::connections::Message::InternetNodesAdd(nodes_entry)) => {
                        // check if we have a valid address
                        let mut valid = false;
                        let mut info = proto::Info::AddSuccess;

                        {
                            // get config
                            let mut config = Configuration::get_mut(state);

                            // add the node to config if the address is valid
                            let address_result: Result<Multiaddr, libp2p::multiaddr::Error> =
                                nodes_entry.address.clone().parse();
                            match address_result {
                                Ok(address) => {
                                    valid = true;

                                    // add to config
                                    config.internet.peers.push(InternetPeer {
                                        address: nodes_entry.address.clone(),
                                        name: nodes_entry.name.clone(),
                                        enabled: true,
                                    });

                                    // connect to node
                                    if let Some(internet) = internet_opt {
                                        let mut connected = false;
                                        // if we already have connection history, check if there is connected
                                        if let Some(peer_id) = Internet::peerid_from_address(
                                            state,
                                            nodes_entry.address.clone(),
                                        ) {
                                            connected = internet.swarm.is_connected(&peer_id);
                                        }
                                        if connected == false
                                            && matches!(internet.status(), TransportStatus::Running)
                                        {
                                            Internet::peer_dial(address, internet.quic, &mut internet.swarm);
                                        }
                                    }
                                }
                                Err(e) => {
                                    log::error!("Not a valid address: {:?}", e);
                                    info = proto::Info::AddErrorInvalid;
                                }
                            }
                        }

                        // save configuration
                        if valid {
                            Configuration::save(state);
                        }

                        // send response message
                        Self::rpc_send_node_list(state, info, request_id);
                    }

                    Some(proto::connections::Message::InternetNodesRename(nodes_entry)) => {
                        let mut info = proto::Info::RemoveErrorNotFound;
                        {
                            let mut nodes: Vec<InternetPeer> = Vec::new();

                            // get config
                            let mut config = Configuration::get_mut(state);

                            // loop through addresses and remove the equal
                            for peer in &config.internet.peers {
                                if peer.address == nodes_entry.address {
                                    // address has been found and is
                                    // therefore removed.
                                    nodes.push(InternetPeer {
                                        address: peer.address.clone(),
                                        name: nodes_entry.name.clone(),
                                        enabled: peer.enabled,
                                    });
                                    info = proto::Info::StateSuccess;
                                } else {
                                    // addresses do not match.
                                    // add this address to the new vector.
                                    nodes.push(peer.clone());
                                }
                            }
                            // add new nodes list to configuration
                            config.internet.peers = nodes;
                        }

                        // save configuration
                        if info == proto::Info::StateSuccess {
                            Configuration::save(state);
                        }
                        // send response
                        Self::rpc_send_node_list(state, info, request_id);
                    }

                    Some(proto::connections::Message::InternetNodesRemove(nodes_entry)) => {
                        let mut info = proto::Info::RemoveErrorNotFound;

                        {
                            let mut nodes: Vec<InternetPeer> = Vec::new();

                            // get config
                            let mut config = Configuration::get_mut(state);

                            // loop through addresses and remove the equal
                            for peer in &config.internet.peers {
                                if peer.address == nodes_entry.address {
                                    // address has been found and is
                                    // therefore removed.
                                    info = proto::Info::RemoveSuccess;
                                } else {
                                    // addresses do not match.
                                    // add this address to the new vector.
                                    nodes.push(peer.clone());
                                }
                            }
                            // add new nodes list to configuration
                            config.internet.peers = nodes;
                        }

                        // save configuration
                        Configuration::save(state);

                        // check connection and disconnect node
                        if let Some(peer_id) =
                            Internet::peerid_from_address(state, nodes_entry.address.clone())
                        {
                            let internet = internet_opt.unwrap();
                            if internet.swarm.is_connected(&peer_id) {
                                if let Err(_) = internet.swarm.disconnect_peer_id(peer_id) {}
                            }
                        }

                        // send response
                        Self::rpc_send_node_list(state, info, request_id);
                    }
                    Some(proto::connections::Message::InternetNodesState(nodes_entry)) => {
                        let mut info = proto::Info::RemoveErrorNotFound;
                        let mut changed_state = false;

                        {
                            let mut nodes: Vec<InternetPeer> = Vec::new();

                            // get config
                            let mut config = Configuration::get_mut(state);

                            // loop through addresses and remove the equal
                            for peer in &config.internet.peers {
                                if peer.address == nodes_entry.address {
                                    // address has been found and is
                                    // therefore removed.
                                    nodes.push(InternetPeer {
                                        address: peer.address.clone(),
                                        name: peer.name.clone(),
                                        enabled: nodes_entry.enabled,
                                    });
                                    info = proto::Info::StateSuccess;

                                    if peer.enabled != nodes_entry.enabled {
                                        changed_state = true;
                                    }
                                } else {
                                    // addresses do not match.
                                    // add this address to the new vector.
                                    nodes.push(peer.clone());
                                }
                            }
                            // add new nodes list to configuration
                            config.internet.peers = nodes;
                        }

                        // save configuration
                        Configuration::save(state);

                        if info == proto::Info::StateSuccess && changed_state == true {
                            let internet = internet_opt.unwrap();
                            // already has connection history, we simply handle banned peer list
                            if nodes_entry.enabled == false {
                                if let Some(peer_id) = Internet::peerid_from_address(
                                    state,
                                    nodes_entry.address.clone(),
                                ) {
                                    if internet.swarm.is_connected(&peer_id) {
                                        if let Err(_) = internet.swarm.disconnect_peer_id(peer_id) {
                                        }
                                    }
                                }
                            } else {
                                let mut connected = false;
                                if let Some(peer_id) = Internet::peerid_from_address(
                                    state,
                                    nodes_entry.address.clone(),
                                ) {
                                    connected = internet.swarm.is_connected(&peer_id);
                                }
                                if connected == false {
                                    let address_result: Result<
                                        Multiaddr,
                                        libp2p::multiaddr::Error,
                                    > = nodes_entry.address.clone().parse();
                                    match address_result {
                                        Ok(address) => {
                                            if matches!(internet.status(), TransportStatus::Running)
                                            {
                                                Internet::peer_dial(address, internet.quic, &mut internet.swarm);
                                            }
                                        }
                                        Err(e) => {
                                            log::error!(
                                                "failed to parse multiaddr '{}': {}",
                                                nodes_entry.address,
                                                e
                                            );
                                        }
                                    }
                                }
                            }
                        }

                        // send response
                        Self::rpc_send_node_list(state, info, request_id);
                    }
                    _ => {}
                }
            }
            Err(error) => {
                log::error!("{:?}", error);
            }
        }
    }

    /// create and send a node list message
    fn rpc_send_node_list(state: &crate::QaulState, info: proto::Info, request_id: String) {
        let mut nodes: Vec<proto::InternetNodesEntry> = Vec::new();

        // get list of peer nodes from config
        let config = Configuration::get(state);

        // fill all the nodes
        for peer in &config.internet.peers {
            nodes.push(proto::InternetNodesEntry {
                address: peer.address.clone(),
                name: peer.name.clone(),
                enabled: peer.enabled,
            });
        }

        // create the protobuf message
        let proto_message = proto::Connections {
            message: Some(proto::connections::Message::InternetNodesList(
                proto::InternetNodesList {
                    info: info as i32,
                    nodes,
                },
            )),
        };

        // send the message
        Self::rpc_send_message(state, proto_message, request_id);
    }

    /// encode and send connections RPC message to UI
    fn rpc_send_message(state: &crate::QaulState, message: proto::Connections, request_id: String) {
        // encode message
        let mut buf = Vec::with_capacity(message.encoded_len());
        message
            .encode(&mut buf)
            .expect("Vec<u8> provides capacity as needed");

        // send message
        Rpc::send_message(
            state,
            buf,
            super::rpc::proto::Modules::Connections.into(),
            request_id,
            Vec::new(),
        );
    }

    /// Handle Transports RPC messages (list, enable/disable).
    pub fn transports_rpc(
        state: &crate::QaulState,
        data: Vec<u8>,
        lan: Option<&mut Lan>,
        internet: Option<&mut Internet>,
        ble: Option<&mut BleTransport>,
        request_id: String,
    ) {
        match transports_proto::Transports::decode(&data[..]) {
            Ok(msg) => match msg.message {
                Some(transports_proto::transports::Message::ListRequest(_)) => {
                    Self::transports_rpc_list(state, lan, internet, ble, request_id);
                }
                Some(transports_proto::transports::Message::SetEnabled(req)) => {
                    Self::transports_rpc_set_enabled(state, req, lan, internet, ble, request_id);
                }
                _ => {
                    log::error!("Unhandled Transports RPC message");
                }
            },
            Err(e) => {
                log::error!("Failed to decode Transports RPC: {:?}", e);
            }
        }
    }

    fn transport_info_from(t: &dyn Transport) -> transports_proto::TransportInfo {
        let status_str = match t.status() {
            transport::TransportStatus::Running => "running",
            transport::TransportStatus::Disabled => "disabled",
            transport::TransportStatus::Error(ref e) => e.as_str(),
        };
        let caps = t.capabilities();
        transports_proto::TransportInfo {
            id: t.id().to_string(),
            label: t.label().to_string(),
            status: status_str.to_string(),
            enabled: t.is_enabled(),
            supports_runtime_toggle: caps.supports_runtime_toggle,
            is_local_only: caps.is_local_only,
        }
    }

    fn transports_rpc_list(
        state: &crate::QaulState,
        lan: Option<&mut Lan>,
        internet: Option<&mut Internet>,
        ble: Option<&mut BleTransport>,
        request_id: String,
    ) {
        let mut transports = Vec::new();
        if let Some(l) = lan {
            transports.push(Self::transport_info_from(l as &dyn Transport));
        }
        if let Some(i) = internet {
            transports.push(Self::transport_info_from(i as &dyn Transport));
        }
        if let Some(b) = ble {
            transports.push(Self::transport_info_from(b as &dyn Transport));
        }

        let response = transports_proto::Transports {
            message: Some(transports_proto::transports::Message::List(
                transports_proto::TransportsList { transports },
            )),
        };

        let mut buf = Vec::with_capacity(response.encoded_len());
        response
            .encode(&mut buf)
            .expect("Vec<u8> provides capacity as needed");

        Rpc::send_message(
            state,
            buf,
            super::rpc::proto::Modules::Transports as i32,
            request_id,
            Vec::new(),
        );
    }

    fn transports_rpc_set_enabled(
        state: &crate::QaulState,
        req: transports_proto::TransportSetEnabled,
        lan: Option<&mut Lan>,
        internet: Option<&mut Internet>,
        ble: Option<&mut BleTransport>,
        request_id: String,
    ) {
        let (success, error) = match req.id.as_str() {
            "lan" => {
                if let Some(l) = lan {
                    let result = if req.enabled {
                        l.start(state)
                    } else {
                        l.stop(state)
                    };
                    match result {
                        Ok(()) => (true, String::new()),
                        Err(e) => (false, e.to_string()),
                    }
                } else {
                    (false, "LAN transport not available".to_string())
                }
            }
            "internet" => {
                if let Some(i) = internet {
                    let result = if req.enabled {
                        i.start(state)
                    } else {
                        i.stop(state)
                    };
                    match result {
                        Ok(()) => (true, String::new()),
                        Err(e) => (false, e.to_string()),
                    }
                } else {
                    (false, "Internet transport not available".to_string())
                }
            }
            "ble" => {
                if let Some(b) = ble {
                    let result = if req.enabled {
                        b.start(state)
                    } else {
                        b.stop(state)
                    };
                    match result {
                        Ok(()) => (true, String::new()),
                        Err(e) => (false, e.to_string()),
                    }
                } else {
                    (false, "BLE transport not available".to_string())
                }
            }
            _ => (false, format!("unknown transport: {}", req.id)),
        };

        let response = transports_proto::Transports {
            message: Some(transports_proto::transports::Message::SetEnabledResult(
                transports_proto::TransportSetEnabledResult {
                    id: req.id,
                    success,
                    error,
                },
            )),
        };

        let mut buf = Vec::with_capacity(response.encoded_len());
        response
            .encode(&mut buf)
            .expect("Vec<u8> provides capacity as needed");

        Rpc::send_message(
            state,
            buf,
            super::rpc::proto::Modules::Transports as i32,
            request_id,
            Vec::new(),
        );
    }
}

#[cfg(test)]
mod ping_failure_tests {
    use super::{ConnectionModule, PingFailureTracker};
    use libp2p::PeerId;

    #[test]
    fn fires_at_the_threshold_and_only_once_per_run() {
        let tracker = PingFailureTracker::new();
        let peer = PeerId::random();

        assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 2));
        assert!(tracker.record_failure(ConnectionModule::Lan, peer, 2));
        // the count is cleared when it fires, so the next failure starts a new run
        assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 2));
        assert!(tracker.record_failure(ConnectionModule::Lan, peer, 2));
    }

    #[test]
    fn a_success_resets_the_count() {
        let tracker = PingFailureTracker::new();
        let peer = PeerId::random();

        assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 2));
        tracker.forget(ConnectionModule::Lan, peer);
        // only consecutive failures count, so this is the first of a new run
        assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 2));
    }

    #[test]
    fn counts_are_per_transport() {
        let tracker = PingFailureTracker::new();
        let peer = PeerId::random();

        assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 2));
        // the same peer over another transport is a separate neighbour entry
        assert!(!tracker.record_failure(ConnectionModule::Internet, peer, 2));
        assert!(tracker.record_failure(ConnectionModule::Lan, peer, 2));
    }

    #[test]
    fn counts_are_per_peer() {
        let tracker = PingFailureTracker::new();
        let (a, b) = (PeerId::random(), PeerId::random());

        assert!(!tracker.record_failure(ConnectionModule::Lan, a, 2));
        assert!(!tracker.record_failure(ConnectionModule::Lan, b, 2));
        assert!(tracker.record_failure(ConnectionModule::Lan, a, 2));
    }

    #[test]
    fn a_threshold_of_one_fires_immediately() {
        let tracker = PingFailureTracker::new();
        assert!(tracker.record_failure(ConnectionModule::Lan, PeerId::random(), 1));
    }

    #[test]
    fn a_threshold_of_zero_never_fires() {
        let tracker = PingFailureTracker::new();
        let peer = PeerId::random();
        for _ in 0..10 {
            assert!(!tracker.record_failure(ConnectionModule::Lan, peer, 0));
        }
    }
}
