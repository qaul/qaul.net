// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! Answering a MANIFEST_REQUEST: delta, full manifest or nothing (spec §8.8, §10.9).

use libp2p::PeerId;
use tokio::sync::mpsc::UnboundedReceiver;

use crate::connections::ConnectionModule;
use crate::router_v2::{
    codec::{
        messages::{ManifestDelta, ManifestRequestItem, NodeManifest},
        Header, RoutingMessage,
    },
    identity::SelfDelegation,
    manifest::{decide_serve, ManifestLog, OriginServeState, ServeDecision},
    table::Node,
    test_utils::*,
    BumpTrigger, OutboundMsg, RouterV2State, Sphere,
};

fn decide(have_version: u32, log_base: u32, committed: u32) -> ServeDecision {
    decide_serve(
        &ManifestRequestItem {
            origin_node_id: [1u8; 8],
            have_version,
            item_flags: 0x00,
        },
        &OriginServeState {
            committed,
            log_base,
            learn_sphere: Some(Sphere::Local),
        },
        Sphere::Local,
    )
}

/// §10.9: only records at or below `log_base` are gone, so a requester at
/// exactly `log_base` can still be served every record it is missing.
#[test]
fn a_requester_at_log_base_gets_a_delta() {
    assert_eq!(decide(4, 4, 5), ServeDecision::Delta { from_version: 4 });
    // versions wrap (§6.2, scaled to 32 bits)
    assert_eq!(
        decide(u32::MAX, u32::MAX, 1),
        ServeDecision::Delta {
            from_version: u32::MAX
        }
    );
}

/// §8.8 serving, step 4.
#[test]
fn a_current_requester_at_log_base_gets_nothing() {
    assert_eq!(decide(5, 5, 5), ServeDecision::Nothing);
}

#[test]
fn a_requester_newer_than_log_base_gets_a_delta() {
    assert_eq!(decide(4, 3, 5), ServeDecision::Delta { from_version: 4 });
}

/// §8.8 serving, step 3.
#[test]
fn a_requester_older_than_log_base_gets_the_full_manifest() {
    assert_eq!(decide(3, 4, 5), ServeDecision::Full);
    assert_eq!(decide(u32::MAX, 0, 1), ServeDecision::Full);
}

/// §8.8 serving, step 3: half the number space apart, neither is fresher.
#[test]
fn an_incomparable_version_gets_the_full_manifest() {
    assert_eq!(decide(4 + (1 << 31), 4, 5), ServeDecision::Full);
}

/// `have_version` is ignored when `have_none` is set (§8.7), and the sphere
/// seal comes before any version check (§8.8 serving, step 2).
#[test]
fn have_none_and_the_sphere_seal_still_come_first() {
    let mut item = ManifestRequestItem {
        origin_node_id: [1u8; 8],
        have_version: 4,
        item_flags: 0x01,
    };
    let mut origin = OriginServeState {
        committed: 5,
        log_base: 4,
        learn_sphere: Some(Sphere::Local),
    };
    assert_eq!(
        decide_serve(&item, &origin, Sphere::Local),
        ServeDecision::Full
    );

    item.item_flags = 0x00;
    origin.learn_sphere = Some(Sphere::Internet);
    assert_eq!(
        decide_serve(&item, &origin, Sphere::Local),
        ServeDecision::Sealed
    );
}

struct Hop {
    state: RouterV2State,
    rx: UnboundedReceiver<OutboundMsg>,
    /// how the next and the previous hop see this one
    peer: PeerId,
}

fn hop() -> Hop {
    let (state, rx) = fresh_state();
    Hop {
        state,
        rx,
        peer: fresh_peer(),
    }
}

/// `to` pulls `origin` from `from`; returns the kind of message that answered.
fn pull(from: &mut Hop, to: &Hop, origin: [u8; 8], version: u32, now: u64) -> RoutingMessage {
    to.state.maybe_request_manifest(from.peer, origin, version);
    let (_, req) = to
        .state
        .drain_manifest_reqs(now)
        .pop()
        .expect("a fresher version must be requested");
    from.state
        .handle_manifest_request(to.peer, ConnectionModule::Lan, req, now)
        .unwrap();

    let out = from.rx.try_recv().expect("the request must be answered");
    let (header, body) = Header::decode(&out.bytes).unwrap();
    match header.message_type {
        RoutingMessage::NodeManifest => to
            .state
            .handle_node_manifest(
                from.peer,
                NodeManifest::decode(body).unwrap(),
                now,
                ConnectionModule::Lan,
            )
            .unwrap(),
        RoutingMessage::ManifestDelta => to
            .state
            .handle_manifest_delta(
                from.peer,
                ManifestDelta::decode(body).unwrap(),
                now,
                ConnectionModule::Lan,
            )
            .unwrap(),
        other => panic!("unexpected answer {other:?}"),
    }
    assert!(from.rx.try_recv().is_err(), "one answer per request");
    header.message_type
}

/// Every hop of a line learned v1 as a full manifest. When the origin moves
/// to v2, the change must travel the whole line as deltas. Serving one hop a
/// full manifest resets its log (§8.8 applying, step 8), which forces full
/// manifests on every hop behind it.
#[test]
fn a_change_travels_a_line_of_nodes_as_deltas() {
    let delegate = |state: &RouterV2State, user: u8| {
        state.add_self_delegation(
            [user; 8],
            0,
            SelfDelegation {
                timeout: 9_000_000,
                entry_signature: [user; 64],
            },
        )
    };

    let mut line: Vec<Hop> = (0..4).map(|_| hop()).collect();
    let origin = line[0].state.host_mk.to_id();
    let origin_mk = line[0].state.host_mk.clone();
    for i in 1..line.len() {
        line[i].state.nodes.write().unwrap().insert(
            origin,
            Node {
                id: origin,
                public_key: Some(origin_mk.clone()),
                manifest_version: 0,
                advertised_version: 0,
                is_gateway: false,
                delegated_users: Vec::new(),
                manifest_signature: None,
                retained_chunks: None,
                learn_sphere: None,
                manifest_log: ManifestLog::default(),
            },
        );
        let (before, after) = (line[i - 1].peer, line[i].peer);
        line[i]
            .state
            .add_neighbour_transport(before, [i as u8; 8], ConnectionModule::Lan);
        line[i - 1].state.add_neighbour_transport(
            after,
            [0x10 + i as u8; 8],
            ConnectionModule::Lan,
        );
    }
    // only the answers to the pulls below are of interest
    for h in &mut line {
        while h.rx.try_recv().is_ok() {}
    }

    delegate(&line[0].state, 1);
    let v1 = line[0]
        .state
        .try_bump_manifest_version(1_000_000, BumpTrigger::Accumulated)
        .unwrap();
    for i in 1..line.len() {
        let (head, tail) = line.split_at_mut(i);
        let kind = pull(&mut head[i - 1], &tail[0], origin, v1, 1_001_000);
        assert_eq!(kind, RoutingMessage::NodeManifest, "hop {i} bootstraps");
    }

    delegate(&line[0].state, 2);
    let v2 = line[0]
        .state
        .try_bump_manifest_version(1_070_000, BumpTrigger::Accumulated)
        .unwrap();
    for i in 1..line.len() {
        let (head, tail) = line.split_at_mut(i);
        let kind = pull(&mut head[i - 1], &tail[0], origin, v2, 1_071_000);
        assert_eq!(kind, RoutingMessage::ManifestDelta, "hop {i}");

        // committing proves the delta verified against the origin's signature
        let node = line[i].state.nodes.read().unwrap().get(&origin).unwrap();
        let node = node.read().unwrap();
        assert_eq!(node.manifest_version, v2, "hop {i}");
        assert_eq!(node.manifest_log.log_base, v1, "hop {i} keeps its history");
        let users: Vec<_> = node.delegated_users.iter().map(|d| d.user_id).collect();
        assert_eq!(users, [[1u8; 8], [2u8; 8]], "hop {i}");
    }
}
