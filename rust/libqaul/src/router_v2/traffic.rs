// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! Per-node tally of router_v2 traffic, by message kind.
//! Instrumentation only.
use std::collections::BTreeMap;

use prost::Message;
use qaul_proto::qaul_net_router_management::{management_message::Body, ManagementMessage};
use tracing::debug;

use crate::{
    connections::ConnectionModule,
    router_v2::{
        codec::{
            messages::{IndexDump, RoutingUpdate},
            Header, RoutingMessage,
        },
        index::RESERVED_INDEX,
        OutboundKind, OutboundMsg, RouterV2State,
    },
};

/// How often the cumulative totals are logged.
pub const TRAFFIC_LOG_INTERVAL_MS: u64 = 5_000;

/// Bumped when the log line's layout changes, so a parser can tell.
pub const TRAFFIC_LOG_FORMAT: u32 = 1;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Direction {
    Out,
    In,
}

impl Direction {
    pub const fn name(self) -> &'static str {
        match self {
            Direction::Out => "out",
            Direction::In => "in",
        }
    }
}

/// The transport a message left or arrived on. BLE 1M and Coded share one
/// bucket: both are the same local radio as far as overhead goes.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Link {
    Lan,
    Internet,
    Ble,
}

impl Link {
    pub const fn of(module: ConnectionModule) -> Option<Link> {
        match module {
            ConnectionModule::Lan => Some(Link::Lan),
            ConnectionModule::Internet => Some(Link::Internet),
            ConnectionModule::Ble1m | ConnectionModule::BleCoded => Some(Link::Ble),
            ConnectionModule::Local | ConnectionModule::None => None,
        }
    }

    pub const fn name(self) -> &'static str {
        match self {
            Link::Lan => "lan",
            Link::Internet => "internet",
            Link::Ble => "ble",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Kind {
    UpdateOrigin,
    /// ROUTING_UPDATE batching relayed entries (§7.1, §7.2).
    UpdateRelay,
    IndexDump,
    NodeManifest,
    ManifestDelta,
    ManifestRequest,
    /// A routing frame that could not be classified
    RoutingUnparsed,
    ProfileRequest,
    ProfileResponse,
    DelegationSubscribe,
    DelegationSubscribeAck,
    DelegationRevoke,
    DelegationRevokeAck,
    /// A management envelope that does not decode, has no body, or has
    /// addressing that is not an 8-byte ID.
    ManagementUnparsed,
}

impl Kind {
    pub const fn name(self) -> &'static str {
        match self {
            Kind::UpdateOrigin => "update_origin",
            Kind::UpdateRelay => "update_relay",
            Kind::IndexDump => "index_dump",
            Kind::NodeManifest => "node_manifest",
            Kind::ManifestDelta => "manifest_delta",
            Kind::ManifestRequest => "manifest_request",
            Kind::RoutingUnparsed => "routing_unparsed",
            Kind::ProfileRequest => "profile_request",
            Kind::ProfileResponse => "profile_response",
            Kind::DelegationSubscribe => "delegation_subscribe",
            Kind::DelegationSubscribeAck => "delegation_subscribe_ack",
            Kind::DelegationRevoke => "delegation_revoke",
            Kind::DelegationRevokeAck => "delegation_revoke_ack",
            Kind::ManagementUnparsed => "management_unparsed",
        }
    }
}

/// One counter cell.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Key {
    pub direction: Direction,
    pub link: Link,
    pub kind: Kind,
    pub transit: bool,
}

impl Key {
    /// `<direction>.<link>.<kind>[.transit]`, the name used in the log line.
    pub fn label(&self) -> String {
        let mut s = format!(
            "{}.{}.{}",
            self.direction.name(),
            self.link.name(),
            self.kind.name()
        );
        if self.transit {
            s.push_str(".transit");
        }
        s
    }
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Tally {
    pub msgs: u64,
    pub bytes: u64,
    /// Index mappings carried
    pub mappings: u64,
    /// Routing entries carried, ROUTING_UPDATE only.
    pub entries: u64,
}

#[derive(Debug, Default)]
pub struct TrafficCounters {
    tallies: BTreeMap<Key, Tally>,
    last_log_ms: Option<u64>,
}

impl TrafficCounters {
    fn add(&mut self, key: Key, bytes: usize, class: Counted) {
        let t = self.tallies.entry(key).or_default();
        t.msgs += 1;
        t.bytes += bytes as u64;
        t.mappings += class.mappings;
        t.entries += class.entries;
    }
}

/// What one message counts as.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct Counted {
    pub kind: Kind,
    pub mappings: u64,
    pub entries: u64,
}

impl Counted {
    const fn bare(kind: Kind) -> Self {
        Counted {
            kind,
            mappings: 0,
            entries: 0,
        }
    }
}

/// Classifies one routing frame
pub(crate) fn classify_routing(frame: &[u8]) -> Counted {
    let Ok((header, rest)) = Header::decode(frame) else {
        return Counted::bare(Kind::RoutingUnparsed);
    };
    let Some(payload) = rest.get(..header.payload_len as usize) else {
        return Counted::bare(Kind::RoutingUnparsed);
    };

    match header.message_type {
        RoutingMessage::RoutingUpdate => match RoutingUpdate::decode(payload) {
            Ok(u) => {
                let origin = u.user_entries.iter().any(|e| e.abs_idx == RESERVED_INDEX)
                    || u.node_entries.iter().any(|e| e.abs_idx == RESERVED_INDEX);
                Counted {
                    kind: if origin {
                        Kind::UpdateOrigin
                    } else {
                        Kind::UpdateRelay
                    },
                    mappings: (u.user_mappings.len() + u.node_mappings.len()) as u64,
                    entries: (u.user_entries.len() + u.node_entries.len()) as u64,
                }
            }
            Err(_) => Counted::bare(Kind::RoutingUnparsed),
        },
        RoutingMessage::IndexDump => match IndexDump::decode(payload) {
            Ok(d) => Counted {
                kind: Kind::IndexDump,
                mappings: (d.user_mappings.len() + d.node_mappings.len()) as u64,
                entries: 0,
            },
            Err(_) => Counted::bare(Kind::RoutingUnparsed),
        },
        RoutingMessage::NodeManifest => Counted::bare(Kind::NodeManifest),
        RoutingMessage::ManifestDelta => Counted::bare(Kind::ManifestDelta),
        RoutingMessage::ManifestRequest => Counted::bare(Kind::ManifestRequest),
    }
}

/// The body kind of a management envelope
fn classify_management(bytes: &[u8], direction: Direction) -> Option<(Kind, [u8; 8], bool)> {
    let envelope = ManagementMessage::decode(bytes).ok()?;
    let kind = match envelope.body.as_ref()? {
        Body::ProfileRequest(_) => Kind::ProfileRequest,
        Body::ProfileResponse(_) => Kind::ProfileResponse,
        Body::DelegationSubscribe(_) => Kind::DelegationSubscribe,
        Body::DelegationSubscribeAck(_) => Kind::DelegationSubscribeAck,
        Body::DelegationRevoke(_) => Kind::DelegationRevoke,
        Body::DelegationRevokeAck(_) => Kind::DelegationRevokeAck,
    };
    let (id, is_node) = match direction {
        Direction::Out => (&envelope.source, envelope.source_is_node),
        Direction::In => (&envelope.destination, envelope.destination_is_node),
    };
    let id: [u8; 8] = id.as_slice().try_into().ok()?;
    Some((kind, id, is_node))
}

impl RouterV2State {
    /// Egress: one frame or envelope handed to `msg.transport`.
    pub fn count_outbound(&self, msg: &OutboundMsg) {
        let Some(link) = Link::of(msg.transport) else {
            return;
        };
        match msg.kind {
            OutboundKind::Routing => self.count(
                Direction::Out,
                link,
                false,
                msg.bytes.len(),
                classify_routing(&msg.bytes),
            ),
            OutboundKind::Management => {
                if link == Link::Ble {
                    return;
                }
                self.count_management(Direction::Out, link, &msg.bytes);
            }
        }
    }

    /// Ingress, routing: one frame, header and payload, as split out of a
    /// received buffer.
    pub(crate) fn count_inbound_routing(&self, transport: ConnectionModule, frame: &[u8]) {
        if let Some(link) = Link::of(transport) {
            self.count(
                Direction::In,
                link,
                false,
                frame.len(),
                classify_routing(frame),
            );
        }
    }

    /// Ingress, routing: bytes the receive loop had to skip or give up on
    /// without a frame it could dispatch.
    pub(crate) fn count_inbound_unparsed(&self, transport: ConnectionModule, len: usize) {
        if len == 0 {
            return;
        }
        if let Some(link) = Link::of(transport) {
            self.count(
                Direction::In,
                link,
                false,
                len,
                Counted::bare(Kind::RoutingUnparsed),
            );
        }
    }

    /// Ingress, management: one envelope, before it is handled.
    pub fn count_inbound_management(&self, transport: ConnectionModule, bytes: &[u8]) {
        if let Some(link) = Link::of(transport) {
            self.count_management(Direction::In, link, bytes);
        }
    }

    fn count_management(&self, direction: Direction, link: Link, bytes: &[u8]) {
        let (kind, transit) = match classify_management(bytes, direction) {
            Some((kind, id, is_node)) => (kind, !self.is_local_identity(id, is_node)),
            None => (Kind::ManagementUnparsed, false),
        };
        self.count(direction, link, transit, bytes.len(), Counted::bare(kind));
    }

    fn count(&self, direction: Direction, link: Link, transit: bool, bytes: usize, class: Counted) {
        let key = Key {
            direction,
            link,
            kind: class.kind,
            transit,
        };
        self.traffic.lock().unwrap().add(key, bytes, class);
    }

    /// A copy of every non-zero cell, in label order.
    pub fn traffic_snapshot(&self) -> Vec<(Key, Tally)> {
        let counters = self.traffic.lock().unwrap();
        counters.tallies.iter().map(|(k, t)| (*k, *t)).collect()
    }

    /// The `router_v2 TRAFFIC` line: cumulative totals, one
    /// `<label>=<msgs>,<bytes>,<mappings>,<entries>` field per non-zero
    /// cell. A line with no fields means nothing has been counted yet.
    pub fn traffic_log_line(&self, now_ms: u64) -> String {
        let mut line = format!("router_v2 TRAFFIC v={TRAFFIC_LOG_FORMAT} ms={now_ms}");
        for (key, t) in self.traffic_snapshot() {
            line.push_str(&format!(
                " {}={},{},{},{}",
                key.label(),
                t.msgs,
                t.bytes,
                t.mappings,
                t.entries
            ));
        }
        line
    }

    /// Logs the totals when [`TRAFFIC_LOG_INTERVAL_MS`] has passed since
    /// the last line, and on the first call.
    pub fn log_traffic_if_due(&self, now_ms: u64) -> bool {
        {
            let mut counters = self.traffic.lock().unwrap();
            if let Some(last) = counters.last_log_ms {
                if now_ms.saturating_sub(last) < TRAFFIC_LOG_INTERVAL_MS {
                    return false;
                }
            }
            counters.last_log_ms = Some(now_ms);
        }
        debug!("{}", self.traffic_log_line(now_ms));
        true
    }
}
