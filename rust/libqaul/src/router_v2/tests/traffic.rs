// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! Per-kind traffic counters (instrumentation for the overhead measurement).
//! The kinds are §8.1's five routing types, with ROUTING_UPDATE split into
//! origin and relay per §7.1, and §11.3's six management bodies.

use std::sync::{Arc, RwLock};

use prost::Message;
use qaul_proto::qaul_net_router_management::{
    management_message::Body, DelegationRevoke, DelegationRevokeAck, DelegationSubscribe,
    DelegationSubscribeAck, ManagementMessage, ProfileRequest, ProfileResponse,
};

use crate::router_v2::*;
use crate::router_v2::{
    codec::{
        messages::{
            IndexDump, ManifestRequest, ManifestRequestItem, Mapping, NodeEntry, RoutingUpdate,
            UserEntry,
        },
        Header, RoutingMessage, PROTOCOL_VERSION,
    },
    index::{Space, RESERVED_INDEX},
    propagation::tick,
    seq::SeqNum,
    table::{RoutingEntry, TargetRef},
    test_utils::*,
    traffic::{classify_routing, Direction, Key, Kind, Link, Tally, TRAFFIC_LOG_INTERVAL_MS},
};

// ---------- helpers ----------

fn frame(msg_type: RoutingMessage, body: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    Header {
        version: PROTOCOL_VERSION,
        message_type: msg_type,
        payload_len: body.len() as u16,
    }
    .encode(&mut out);
    out.extend_from_slice(body);
    out
}

fn update_frame(update: &RoutingUpdate) -> Vec<u8> {
    let mut body = Vec::new();
    update.encode(&mut body).unwrap();
    frame(RoutingMessage::RoutingUpdate, &body)
}

fn mapping(abs_idx: u16, id: u8) -> Mapping {
    Mapping {
        abs_idx,
        target_id: [id; 8],
        version: 1,
    }
}

fn user_entry(abs_idx: u16) -> UserEntry {
    UserEntry {
        local_only: true,
        hop_count: 1,
        metric: 10,
        seq: 3,
        abs_idx,
    }
}

fn node_entry(abs_idx: u16) -> NodeEntry {
    NodeEntry {
        local_only: true,
        hop_count: 1,
        metric: 10,
        seq: 3,
        abs_idx,
        manifest_version: 1,
    }
}

/// a user-form origin update: one entry at the reserved index, plus the
/// introduction of that index
fn user_origin() -> RoutingUpdate {
    RoutingUpdate {
        user_mappings: vec![mapping(RESERVED_INDEX, 1)],
        node_mappings: Vec::new(),
        user_entries: vec![user_entry(RESERVED_INDEX)],
        node_entries: Vec::new(),
    }
}

/// a relay batch: three entries, one new mapping
fn relay_batch() -> RoutingUpdate {
    RoutingUpdate {
        user_mappings: vec![mapping(9, 2)],
        node_mappings: Vec::new(),
        user_entries: vec![user_entry(4), user_entry(9)],
        node_entries: vec![node_entry(12)],
    }
}

fn index_dump_frame(n_user: u16, n_node: u16) -> Vec<u8> {
    let dump = IndexDump {
        chunk_index: 0,
        chunk_count: 1,
        user_mappings: (1..=n_user).map(|i| mapping(i, i as u8)).collect(),
        node_mappings: (1..=n_node).map(|i| mapping(i, 100 + i as u8)).collect(),
    };
    let mut body = Vec::new();
    dump.encode(&mut body).unwrap();
    frame(RoutingMessage::IndexDump, &body)
}

fn manifest_request_frame() -> Vec<u8> {
    let req = ManifestRequest {
        items: vec![ManifestRequestItem {
            origin_node_id: [5; 8],
            have_version: 0,
            item_flags: 1,
        }],
    };
    let mut body = Vec::new();
    req.encode(&mut body).unwrap();
    frame(RoutingMessage::ManifestRequest, &body)
}

fn cell(
    state: &RouterV2State,
    direction: Direction,
    link: Link,
    kind: Kind,
    transit: bool,
) -> Tally {
    let key = Key {
        direction,
        link,
        kind,
        transit,
    };
    state
        .traffic_snapshot()
        .into_iter()
        .find(|(k, _)| *k == key)
        .map(|(_, t)| t)
        .unwrap_or_default()
}

fn total_bytes(state: &RouterV2State, direction: Direction) -> u64 {
    state
        .traffic_snapshot()
        .iter()
        .filter(|(k, _)| k.direction == direction)
        .map(|(_, t)| t.bytes)
        .sum()
}

fn routing_out(transport: ConnectionModule, bytes: Vec<u8>) -> OutboundMsg {
    OutboundMsg {
        peer: fresh_peer(),
        transport,
        kind: OutboundKind::Routing,
        bytes,
    }
}

fn management_out(transport: ConnectionModule, bytes: Vec<u8>) -> OutboundMsg {
    OutboundMsg {
        peer: fresh_peer(),
        transport,
        kind: OutboundKind::Management,
        bytes,
    }
}

fn envelope(source: [u8; 8], destination: [u8; 8], body: Body) -> Vec<u8> {
    ManagementMessage {
        version: management::MANAGEMENT_VERSION,
        destination: destination.to_vec(),
        destination_is_node: false,
        source: source.to_vec(),
        source_is_node: false,
        request_id: 7,
        body: Some(body),
    }
    .encode_to_vec()
}

fn hosted(state: &RouterV2State) -> [u8; 8] {
    let id = [0xAB; 8];
    state.register_hosted_user(id, 1, fresh_multikey());
    id
}

// ---------- classification ----------

#[test]
fn an_update_carrying_the_reserved_index_is_an_origin() {
    let c = classify_routing(&update_frame(&user_origin()));
    assert_eq!(c.kind, Kind::UpdateOrigin);
    assert_eq!((c.mappings, c.entries), (1, 1));
}

#[test]
fn a_node_form_origin_is_an_origin_too() {
    let origin = RoutingUpdate {
        user_mappings: Vec::new(),
        node_mappings: Vec::new(),
        user_entries: Vec::new(),
        node_entries: vec![node_entry(RESERVED_INDEX)],
    };
    let c = classify_routing(&update_frame(&origin));
    assert_eq!(c.kind, Kind::UpdateOrigin);
    assert_eq!((c.mappings, c.entries), (0, 1));
}

#[test]
fn an_update_without_the_reserved_index_is_a_relay() {
    let c = classify_routing(&update_frame(&relay_batch()));
    assert_eq!(c.kind, Kind::UpdateRelay);
    assert_eq!((c.mappings, c.entries), (1, 3));
}

/// A relay batch whose entries are all suppressed can still go out to
/// carry pending introductions (§3.6).
#[test]
fn a_mapping_only_update_is_a_relay() {
    let update = RoutingUpdate {
        user_mappings: vec![mapping(3, 3), mapping(4, 4)],
        node_mappings: vec![mapping(8, 8)],
        user_entries: Vec::new(),
        node_entries: Vec::new(),
    };
    let c = classify_routing(&update_frame(&update));
    assert_eq!(c.kind, Kind::UpdateRelay);
    assert_eq!((c.mappings, c.entries), (3, 0));
}

#[test]
fn an_index_dump_counts_its_mappings_in_both_spaces() {
    let c = classify_routing(&index_dump_frame(4, 2));
    assert_eq!(c.kind, Kind::IndexDump);
    assert_eq!((c.mappings, c.entries), (6, 0));
}

#[test]
fn manifest_kinds_are_classified_by_their_header() {
    assert_eq!(
        classify_routing(&manifest_request_frame()).kind,
        Kind::ManifestRequest
    );
    // the body is not decoded, so any payload is classified by type alone
    assert_eq!(
        classify_routing(&frame(RoutingMessage::NodeManifest, &[0; 40])).kind,
        Kind::NodeManifest
    );
    assert_eq!(
        classify_routing(&frame(RoutingMessage::ManifestDelta, &[0; 40])).kind,
        Kind::ManifestDelta
    );
}

#[test]
fn frames_that_cannot_be_read_are_unparsed() {
    // unknown type byte
    assert_eq!(
        classify_routing(&[PROTOCOL_VERSION, 0x7F, 0, 0]).kind,
        Kind::RoutingUnparsed
    );
    // unknown version
    assert_eq!(
        classify_routing(&[0xFE, 0x01, 0, 0]).kind,
        Kind::RoutingUnparsed
    );
    // short header
    assert_eq!(
        classify_routing(&[PROTOCOL_VERSION]).kind,
        Kind::RoutingUnparsed
    );
    // payload_len beyond the frame
    let mut truncated = update_frame(&relay_batch());
    truncated.truncate(truncated.len() - 2);
    assert_eq!(classify_routing(&truncated).kind, Kind::RoutingUnparsed);
    // a routing update body that does not decode
    assert_eq!(
        classify_routing(&frame(RoutingMessage::RoutingUpdate, &[3])).kind,
        Kind::RoutingUnparsed
    );
}

// ---------- egress ----------

/// The counts come from what the router actually queued in one pass.
#[test]
fn a_router_pass_is_counted_as_origin_and_relay_byte_for_byte() {
    let (state, mut rx) = fresh_state();
    let lan = fresh_peer();
    state.add_neighbour_transport(lan, [10; 8], ConnectionModule::Lan);
    state.add_neighbour_transport(fresh_peer(), [11; 8], ConnectionModule::Internet);

    let relayed = install_user(&state, [33; 8], 0);
    bind_own_dict(&state, Space::User, 7, [33; 8]);
    bind_own_dict(&state, Space::Node, 5, [42; 8]);
    let entry = RoutingEntry {
        target_index: 0,
        target: TargetRef::User(relayed),
        seq_num: SeqNum::from(0u16),
        metric: 0,
        next_hop: 5,
        transport: ConnectionModule::Lan,
        last_update: 0,
        hop_count: 0,
        local_only: true,
    };
    state
        .routing_table
        .write()
        .unwrap()
        .set(Space::User, 7, Arc::new(RwLock::new(entry)));
    state.relay_queue.write().unwrap().insert((Space::User, 7));

    tick(&state, 1_000, true);

    let queued: Vec<OutboundMsg> = std::iter::from_fn(|| rx.try_recv().ok()).collect();
    assert!(!queued.is_empty());
    for msg in &queued {
        state.count_outbound(msg);
    }

    let lan_bytes: Vec<usize> = queued
        .iter()
        .filter(|m| m.peer == lan)
        .map(|m| m.bytes.len())
        .collect();
    assert_eq!(lan_bytes.len(), 2, "one origin update, one relay batch");

    let origin = cell(&state, Direction::Out, Link::Lan, Kind::UpdateOrigin, false);
    let relay = cell(&state, Direction::Out, Link::Lan, Kind::UpdateRelay, false);
    assert_eq!((origin.msgs, origin.entries), (1, 1));
    assert_eq!((relay.msgs, relay.entries), (1, 1));
    assert_eq!(
        origin.bytes + relay.bytes,
        lan_bytes.iter().sum::<usize>() as u64
    );
    assert_eq!(origin.bytes, lan_bytes[0] as u64, "the origin goes first");

    let queued_total: usize = queued.iter().map(|m| m.bytes.len()).sum();
    assert_eq!(total_bytes(&state, Direction::Out), queued_total as u64);
    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Internet,
            Kind::UpdateRelay,
            false
        )
        .msgs,
        0,
        "a local_only entry does not cross into the Internet sphere (§7.4)"
    );
}

#[test]
fn each_transport_is_its_own_bucket_and_ble_variants_share_one() {
    let (state, _rx) = fresh_state();
    let bytes = update_frame(&relay_batch());
    for t in [
        ConnectionModule::Lan,
        ConnectionModule::Internet,
        ConnectionModule::Ble1m,
        ConnectionModule::BleCoded,
    ] {
        state.count_outbound(&routing_out(t, bytes.clone()));
    }
    let n = bytes.len() as u64;
    assert_eq!(
        cell(&state, Direction::Out, Link::Lan, Kind::UpdateRelay, false),
        Tally {
            msgs: 1,
            bytes: n,
            mappings: 1,
            entries: 3
        }
    );
    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Internet,
            Kind::UpdateRelay,
            false
        )
        .bytes,
        n
    );
    assert_eq!(
        cell(&state, Direction::Out, Link::Ble, Kind::UpdateRelay, false).msgs,
        2
    );
}

#[test]
fn unsendable_transports_are_not_counted() {
    let (state, _rx) = fresh_state();
    let bytes = update_frame(&relay_batch());
    state.count_outbound(&routing_out(ConnectionModule::Local, bytes.clone()));
    state.count_outbound(&routing_out(ConnectionModule::None, bytes));
    assert!(state.traffic_snapshot().is_empty());
}

/// The BLE module drops management envelopes instead of sending them.
#[test]
fn management_over_ble_is_not_counted_as_sent() {
    let (state, _rx) = fresh_state();
    let own = hosted(&state);
    let bytes = envelope(own, [2; 8], Body::ProfileRequest(ProfileRequest::default()));
    state.count_outbound(&management_out(ConnectionModule::Ble1m, bytes.clone()));
    state.count_outbound(&management_out(ConnectionModule::BleCoded, bytes.clone()));
    assert!(state.traffic_snapshot().is_empty());

    state.count_outbound(&management_out(ConnectionModule::Lan, bytes.clone()));
    let t = cell(
        &state,
        Direction::Out,
        Link::Lan,
        Kind::ProfileRequest,
        false,
    );
    assert_eq!((t.msgs, t.bytes), (1, bytes.len() as u64));
}

#[test]
fn every_management_body_has_its_own_kind() {
    let (state, _rx) = fresh_state();
    let own = hosted(&state);
    let bodies = [
        (
            Body::ProfileRequest(ProfileRequest::default()),
            Kind::ProfileRequest,
        ),
        (
            Body::ProfileResponse(ProfileResponse::default()),
            Kind::ProfileResponse,
        ),
        (
            Body::DelegationSubscribe(DelegationSubscribe::default()),
            Kind::DelegationSubscribe,
        ),
        (
            Body::DelegationSubscribeAck(DelegationSubscribeAck::default()),
            Kind::DelegationSubscribeAck,
        ),
        (
            Body::DelegationRevoke(DelegationRevoke::default()),
            Kind::DelegationRevoke,
        ),
        (
            Body::DelegationRevokeAck(DelegationRevokeAck::default()),
            Kind::DelegationRevokeAck,
        ),
    ];
    for (body, kind) in bodies {
        let bytes = envelope(own, [2; 8], body);
        state.count_outbound(&management_out(ConnectionModule::Internet, bytes.clone()));
        let t = cell(&state, Direction::Out, Link::Internet, kind, false);
        assert_eq!((t.msgs, t.bytes), (1, bytes.len() as u64), "{kind:?}");
    }
}

/// Sending: own when the source is one of this node's identities, which
/// covers both its requests and its replies (§11.4).
#[test]
fn a_forwarded_envelope_is_transit_and_an_own_one_is_not() {
    let (state, _rx) = fresh_state();
    let own = hosted(&state);
    let body = || Body::ProfileResponse(ProfileResponse::default());

    state.count_outbound(&management_out(
        ConnectionModule::Lan,
        envelope(own, [2; 8], body()),
    ));
    state.count_outbound(&management_out(
        ConnectionModule::Lan,
        envelope([3; 8], [2; 8], body()),
    ));

    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Lan,
            Kind::ProfileResponse,
            false
        )
        .msgs,
        1
    );
    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Lan,
            Kind::ProfileResponse,
            true
        )
        .msgs,
        1
    );
}

#[test]
fn the_node_identity_counts_as_own() {
    let (state, _rx) = fresh_state();
    let bytes = ManagementMessage {
        version: management::MANAGEMENT_VERSION,
        destination: [2; 8].to_vec(),
        destination_is_node: true,
        source: state.host_mk.to_id().to_vec(),
        source_is_node: true,
        request_id: 1,
        body: Some(Body::DelegationSubscribe(DelegationSubscribe::default())),
    }
    .encode_to_vec();
    state.count_outbound(&management_out(ConnectionModule::Internet, bytes));
    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Internet,
            Kind::DelegationSubscribe,
            false
        )
        .msgs,
        1
    );
}

#[test]
fn an_envelope_that_cannot_be_read_is_unparsed() {
    let (state, _rx) = fresh_state();
    // not protobuf
    state.count_outbound(&management_out(ConnectionModule::Lan, vec![0xFF; 5]));
    // no body
    let empty = ManagementMessage {
        version: management::MANAGEMENT_VERSION,
        destination: [2; 8].to_vec(),
        source: [3; 8].to_vec(),
        ..Default::default()
    }
    .encode_to_vec();
    state.count_outbound(&management_out(ConnectionModule::Lan, empty));
    // a source that is not an 8-byte ID
    let short_id = ManagementMessage {
        version: management::MANAGEMENT_VERSION,
        destination: [2; 8].to_vec(),
        source: vec![3; 4],
        body: Some(Body::ProfileRequest(ProfileRequest::default())),
        ..Default::default()
    }
    .encode_to_vec();
    state.count_outbound(&management_out(ConnectionModule::Lan, short_id));

    assert_eq!(
        cell(
            &state,
            Direction::Out,
            Link::Lan,
            Kind::ManagementUnparsed,
            false
        )
        .msgs,
        3
    );
}

// ---------- ingress ----------

/// One received buffer can hold several frames; each is counted on its
/// own, and every byte of the buffer lands in exactly one cell.
#[test]
fn every_frame_in_a_buffer_is_counted_on_its_own() {
    let (state, _rx) = fresh_state();
    let peer = add_neighbour(&state);

    let origin = update_frame(&user_origin());
    let relay = update_frame(&relay_batch());
    let dump = index_dump_frame(2, 1);
    let request = manifest_request_frame();
    let buf = [origin.clone(), relay.clone(), dump.clone(), request.clone()].concat();

    state
        .received(peer, ConnectionModule::Lan, None, &buf, 1_000)
        .unwrap();

    let lan = |kind| cell(&state, Direction::In, Link::Lan, kind, false);
    assert_eq!(
        lan(Kind::UpdateOrigin),
        Tally {
            msgs: 1,
            bytes: origin.len() as u64,
            mappings: 1,
            entries: 1
        }
    );
    assert_eq!(
        lan(Kind::UpdateRelay),
        Tally {
            msgs: 1,
            bytes: relay.len() as u64,
            mappings: 1,
            entries: 3
        }
    );
    assert_eq!(
        lan(Kind::IndexDump),
        Tally {
            msgs: 1,
            bytes: dump.len() as u64,
            mappings: 3,
            entries: 0
        }
    );
    assert_eq!(lan(Kind::ManifestRequest).bytes, request.len() as u64);
    assert_eq!(total_bytes(&state, Direction::In), buf.len() as u64);
}

/// §8.2: an unknown version is skipped by its payload_len and the next
/// frame is still read.
#[test]
fn a_skipped_frame_is_unparsed_and_the_next_one_still_counts() {
    let (state, _rx) = fresh_state();
    let peer = add_neighbour(&state);

    let unknown = [vec![0xFE, 0x01, 0x00, 0x03], vec![1, 2, 3]].concat();
    let relay = update_frame(&relay_batch());
    let buf = [unknown.clone(), relay.clone()].concat();

    state
        .received(peer, ConnectionModule::Internet, None, &buf, 1_000)
        .unwrap();

    let t = cell(
        &state,
        Direction::In,
        Link::Internet,
        Kind::RoutingUnparsed,
        false,
    );
    assert_eq!((t.msgs, t.bytes), (1, unknown.len() as u64));
    assert_eq!(
        cell(
            &state,
            Direction::In,
            Link::Internet,
            Kind::UpdateRelay,
            false
        )
        .msgs,
        1
    );
    assert_eq!(total_bytes(&state, Direction::In), buf.len() as u64);
}

#[test]
fn a_truncated_tail_is_counted_as_unparsed() {
    let (state, _rx) = fresh_state();
    let peer = add_neighbour(&state);

    let relay = update_frame(&relay_batch());
    let mut tail = update_frame(&relay_batch());
    tail.truncate(tail.len() - 3);
    let garbage = vec![PROTOCOL_VERSION, 0x7F, 0x00];
    let buf = [relay.clone(), tail.clone()].concat();

    state
        .received(peer, ConnectionModule::Lan, None, &buf, 1_000)
        .unwrap();
    state
        .received(peer, ConnectionModule::Lan, None, &garbage, 1_000)
        .unwrap();

    let t = cell(
        &state,
        Direction::In,
        Link::Lan,
        Kind::RoutingUnparsed,
        false,
    );
    assert_eq!((t.msgs, t.bytes), (2, (tail.len() + garbage.len()) as u64));
    assert_eq!(
        total_bytes(&state, Direction::In),
        (buf.len() + garbage.len()) as u64
    );
}

/// A frame whose body fails to decode is still overhead that arrived.
#[test]
fn an_undecodable_body_is_counted_as_unparsed() {
    let (state, _rx) = fresh_state();
    let peer = add_neighbour(&state);
    let bad = frame(RoutingMessage::RoutingUpdate, &[3]);

    state
        .received(peer, ConnectionModule::Lan, None, &bad, 1_000)
        .unwrap();

    let t = cell(
        &state,
        Direction::In,
        Link::Lan,
        Kind::RoutingUnparsed,
        false,
    );
    assert_eq!((t.msgs, t.bytes), (1, bad.len() as u64));
}

/// Receiving: own when the destination is one of this node's identities,
/// transit when this node only forwards it (§11.4 steps 1 and 2).
#[test]
fn an_envelope_for_us_is_own_and_one_passing_through_is_transit() {
    let (state, _rx) = fresh_state();
    let own = hosted(&state);
    let body = || Body::ProfileRequest(ProfileRequest::default());

    let to_us = envelope([3; 8], own, body());
    let passing = envelope([3; 8], [4; 8], body());
    state.count_inbound_management(ConnectionModule::Internet, &to_us);
    state.count_inbound_management(ConnectionModule::Internet, &passing);
    state.count_inbound_management(ConnectionModule::Internet, &passing);

    let mine = cell(
        &state,
        Direction::In,
        Link::Internet,
        Kind::ProfileRequest,
        false,
    );
    let transit = cell(
        &state,
        Direction::In,
        Link::Internet,
        Kind::ProfileRequest,
        true,
    );
    assert_eq!((mine.msgs, mine.bytes), (1, to_us.len() as u64));
    assert_eq!((transit.msgs, transit.bytes), (2, 2 * passing.len() as u64));
}

// ---------- the log line ----------

#[test]
fn the_log_line_lists_every_cell_with_four_fields() {
    let (state, _rx) = fresh_state();
    assert_eq!(state.traffic_log_line(5), "router_v2 TRAFFIC v=1 ms=5");

    let relay = update_frame(&relay_batch());
    state.count_outbound(&routing_out(ConnectionModule::Lan, relay.clone()));
    let passing = envelope(
        [3; 8],
        [4; 8],
        Body::ProfileRequest(ProfileRequest::default()),
    );
    state.count_inbound_management(ConnectionModule::Internet, &passing);

    assert_eq!(
        state.traffic_log_line(10_000),
        format!(
            "router_v2 TRAFFIC v=1 ms=10000 out.lan.update_relay=1,{},1,3 \
             in.internet.profile_request.transit=1,{},0,0",
            relay.len(),
            passing.len()
        )
    );
}

#[test]
fn the_log_is_written_at_most_once_per_interval() {
    let (state, _rx) = fresh_state();
    assert!(state.log_traffic_if_due(1_000), "the first call logs");
    assert!(!state.log_traffic_if_due(1_000 + TRAFFIC_LOG_INTERVAL_MS - 1));
    assert!(state.log_traffic_if_due(1_000 + TRAFFIC_LOG_INTERVAL_MS));
    assert!(!state.log_traffic_if_due(1_000 + TRAFFIC_LOG_INTERVAL_MS + 1_000));
}
