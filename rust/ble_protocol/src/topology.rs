// Copyright (c) 2026 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

use std::collections::HashSet;

use crate::constants::MAX_CONNECTIONS;
use crate::gossip::{LinkState, Prefix};

// *********     Stage 1 helpers     **********

/// Finds whether the prefix provided is contained in the neighbourhood/
pub fn is_reachable(prefix: Prefix, link_state: &LinkState) -> bool {
    link_state.values().any(|(list, _)| list.neighbours.contains(&prefix))
}

/// Returns the degree (number of neighbours) of the node if its found in the neighbourhood.
pub fn degree_of(key: Prefix, our_prefix: Prefix, our_degree: usize, link_state: &LinkState) -> usize {
    if key == our_prefix { 
        our_degree
    } else {
        match link_state.get(&key) {
            Some((list, _)) => list.neighbours.len(),
            None => 0,
        }
    }
}

/// Free slots (`MAX_CONNECTIONS`` - degree) summed over every node we have a list from in the neighbourhood, plus us.
/// With `hypothetical`, treats it as if we had linked to it: both ends count one more, so adding an edge will be
/// the exact inverse of dropping it, and Stage 1 and Stage 2 agree.
pub fn open_slots(hypothetical: Option<Prefix>, our_prefix: Prefix, our_degree: usize, link_state: &LinkState) -> usize {
    // A set, so a hypothetical peer that's already in the neighborhood isnt counted twice
    let mut ball: HashSet<Prefix> = link_state.keys().copied().collect();
    ball.insert(our_prefix);
    ball.extend(hypothetical);
    ball.iter()
        .map(|&key| {
            let degree = degree_of(key, our_prefix, our_degree, link_state);
            let bumped = if hypothetical.is_some() && (key == our_prefix || Some(key) == hypothetical) {
                degree + 1
            } else {
                degree
            };
            MAX_CONNECTIONS.saturating_sub(bumped)
        })
        .sum()
}

// *********     Stage 2 helpers     **********

/// Only one node in the view acts per round: we are elected unless a sealed node has a lower
/// prefix than ours. TODO: is this too limiting? what if the lowest node cant drop because of no triangles.
pub fn is_elected(our_prefix: Prefix, link_state: &LinkState) -> bool {
    link_state.iter().all(|(origin, (list, _))| !list.sealed || *origin >= our_prefix)
}

/// Is dropping our link to a `peer` safe: another of our direct neighbours lists `peer` too, so we keep a
/// two hop path to it.
pub fn is_triangle(peer: Prefix, our_neighbours: &[Prefix], link_state: &LinkState) -> bool {
    our_neighbours.iter().any(|&other| {
        other != peer && link_state.get(&other).is_some_and(|(list, _)| list.neighbours.contains(&peer))
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    use crate::QAUL_ID_ADVERT_BYTES;
    use crate::gossip::NeighbourList;

    const US: Prefix = [1; QAUL_ID_ADVERT_BYTES];
    const A: Prefix = [2; QAUL_ID_ADVERT_BYTES];
    const B: Prefix = [3; QAUL_ID_ADVERT_BYTES];
    const C: Prefix = [4; QAUL_ID_ADVERT_BYTES];
    const LOW: Prefix = [0; QAUL_ID_ADVERT_BYTES];

    /// A table from (origin, sealed, its neighbours).
    fn table(entries: &[(Prefix, bool, &[Prefix])]) -> LinkState {
        entries
            .iter()
            .map(|&(origin, sealed, neighbours)| {
                let list = NeighbourList { origin, seq: 0, ttl: 1, sealed, neighbours: neighbours.to_vec() };
                (origin, (list, Instant::now()))
            })
            .collect()
    }

    #[test]
    fn reachable_only_when_some_list_names_it() {
        let ls = table(&[(A, false, &[B])]);
        assert!(is_reachable(B, &ls));
        assert!(!is_reachable(C, &ls));
        assert!(!is_reachable(A, &ls), "being an origin isn't enough, someone has to list it");
    }

    #[test]
    fn degree_is_ours_list_length_or_zero() {
        let ls = table(&[(A, false, &[US, B, C])]);
        assert_eq!(degree_of(US, US, 2, &ls), 2);
        assert_eq!(degree_of(A, US, 2, &ls), 3);
        assert_eq!(degree_of(C, US, 2, &ls), 0, "no list from C");
    }

    #[test]
    fn open_slots_sums_free_slots_over_us_and_the_table() {
        let ls = table(&[(A, false, &[US]), (B, false, &[A, C, US, LOW])]);
        // us 4-1, A 4-1, B 4-4
        assert_eq!(open_slots(None, US, 1, &ls), 6);
    }

    #[test]
    fn open_slots_never_underflows_on_an_oversized_list() {
        let ls = table(&[(A, false, &[US, B, C, LOW, [9; QAUL_ID_ADVERT_BYTES]])]);
        assert_eq!(open_slots(None, US, MAX_CONNECTIONS, &ls), 0);
    }

    #[test]
    fn hypothetical_bumps_both_ends_once() {
        // A already has a list, so it must not be counted twice.
        let ls = table(&[(A, false, &[B])]);
        // without: us 4-1 + A 4-1 = 6. with us<->A: us 4-2 + A 4-2 = 4
        assert_eq!(open_slots(None, US, 1, &ls), 6);
        assert_eq!(open_slots(Some(A), US, 1, &ls), 4);
        // C has no list: it joins the ball with degree 0+1
        assert_eq!(open_slots(Some(C), US, 1, &ls), (4 - 2) + (4 - 1) + (4 - 1));
    }

    #[test]
    fn adding_an_edge_is_the_inverse_of_dropping_it() {
        // Before: we aren't linked to A. Hypothetically adding it...
        let before = table(&[(A, false, &[B, C])]);
        let added = open_slots(Some(A), US, 2, &before);
        // ...must equal the state once the link really exists.
        let after = table(&[(A, false, &[B, C, US])]);
        assert_eq!(added, open_slots(None, US, 3, &after));
    }

    #[test]
    fn elected_unless_a_lower_node_is_sealed() {
        assert!(is_elected(US, &table(&[])));
        assert!(is_elected(US, &table(&[(LOW, false, &[])])), "lower but not sealed");
        assert!(is_elected(US, &table(&[(A, true, &[])])), "sealed but higher");
        assert!(!is_elected(US, &table(&[(LOW, true, &[])])));
    }

    #[test]
    fn triangle_needs_another_neighbour_listing_the_peer() {
        let ls = table(&[(A, false, &[B]), (B, false, &[A]), (C, false, &[B])]);
        assert!(is_triangle(B, &[A, B], &ls), "A is our neighbour and lists B");
        assert!(!is_triangle(B, &[B], &ls), "B is our only neighbour");
        assert!(!is_triangle(B, &[B, LOW], &ls), "our other neighbour sent no list");
        // C lists B but isn't our neighbour, so it's no path for us.
        let only_c = table(&[(C, false, &[B])]);
        assert!(!is_triangle(B, &[B], &only_c));
    }
}
