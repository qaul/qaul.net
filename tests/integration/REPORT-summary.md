# qaul routing tests: summary

8 December 2026. Branch `test/v2-router`.

This replaces five earlier, longer reports. They are no longer in the folder,
but git history has them, last at commit `42044e41`:

| Earlier report | What it covered | When |
|---|---|---|
| `REPORT.md` | the old router (v1) on small networks | March 2026 |
| `REPORT-v1-vs-v2.md` | the old router against the new one (v2) | October and November |
| `REPORT-real-internet.md` | a 109-device world, partly over the real Internet | 12 to 19 November |
| `REPORT-ring-world.md` | 296 devices in ten villages joined in a ring | 24 and 25 November |
| `REPORT-overhead.md` | how much data routing uses per device | 3 December |

Every test ran on simulated networks, on a laptop and on our server
test.qaul.net, some of them across the real Internet between the two. Nothing
has run on real phones or over Bluetooth yet. Most results come from one or two
runs.

## In short

- v2 builds its routes 4 to 20 times faster than v1, and works where v1 never
  finished: a chain of 10 devices (v1 failed, v2 took 4.4 s) and a chain of 50
  (v2 took 32 to 36 s).
- In the delivery tests every message arrived: 105 of 105 in the lab, 100 of
  100 over the real Internet, and 200 of 200 in the two ring networks.
- A device keeps track only of its own community. Messages to anyone else go
  through the community's gateway, the device with Internet access. No device
  held another community's users in any test. In v1 every device held everyone.
- When a server or a person drops out, the network reroutes on its own: within
  35 s for a lost server, and within 10 s of a person coming back.
- The cost is data. v2 sends 24% to 87% more than v1, almost all of it the
  overhead of sending many small messages one at a time.
- Each hop across the real Internet adds about 165 ms to a message, most likely
  for the same reason.
- One radio network of 220 devices does not work: its routes go in circles and
  the devices overload the computer they run on (section 6). Not fixed yet.

## 1. The old router, March 2026

Five networks of 5 to 25 devices.

- Direct messages arrived in 5 to 6 s on every network that formed, and the
  devices passing them on never saw their content.
- Group posts (the feed) reached everyone on networks of up to 9 devices, but
  not on 16 or 25. On the 16-device grid one device was cut off entirely.
- A chain of 10 devices never formed: 7 of 10 had found each other after 400 s.
- With 30% or 50% of packets lost on one link, every message still arrived. At
  80%, none did on a chain, which has no other way round. On a grid, which has,
  all of them did.

## 2. New router against old, in the lab

### Chains and grids, October

| | v1 | v2 |
|---|---|---|
| First device has routes to all others | 30 to 146 s | 7.4 to 8.5 s |
| Chain of 10, first device knows the last | failed, 7 of 10 after 400 s | 4.4 s |
| Chain of 50 | not tested | 32 to 36 s |
| Direct messages | within 5 s | within 5 s, once 25 s |
| Loss on one link of a chain, 30 / 50 / 80% | 100 / 100 / 0% delivered | 100 / 100 / 10% |

Group posts were unreliable under both. v2 does not change the code that
carries them.

### Communities joined over the Internet, November

Three networks, each a set of communities whose gateways link to one central
server: 3 communities of 10, 10 of 10, and 3 of 50. Two runs per router on each.

| | v1 | v2 |
|---|---|---|
| A community has all its own routes | 112 to 388 s | 14 to 30 s |
| Every gateway knows every user (3x10 / 10x10 / 3x50) | 435–566 / 192–293 / 176–449 s | 128 / 147 / 247 s |
| Devices holding users from other communities | all of them | none |
| First message between the two farthest people | 3.3 to 79 s, failed once | 3.1 to 3.4 s |
| A gateway loses its Internet link: noticed after | about 100 s, never on 3x50 | 12 to 37 s |
| Data sent in normal running | | 24% to 87% more than v1 |
| Data sent while starting up | | 34% more to 3.8 times as much |

v1 did better in three places. It sends less data. On the deepest communities
(3 of 50) the farthest person became reachable sooner, 104 to 118 s against
134 s. And after a gateway gets its Internet back, the far side sees its
community again in 23 to 63 s under v1, against 66 to 79 s under v2.

## 3. A realistic world over the real Internet, 12 to 19 November

109 devices: a town of 40, four villages, a hamlet, an island with no Internet,
two servers and three people abroad. 107 ran on the laptop and 2 on the server.
Six links crossed the real Internet, at 113 to 148 ms round trip.

- The network formed in all 7 runs, lab only and over the real Internet alike.
  Every gateway knew everyone reachable 127 to 199 s after connecting. The wait
  comes from gateways publishing their member lists at most once a minute, not
  from the Internet delay.
- 105 of 105 messages arrived in the lab and 100 of 100 over the real Internet.
  Messages to the island did not arrive, as expected.
- Messages that stayed in the lab took about 90 to 140 ms. Those that went out
  to the server and back took about 480 ms, against about 150 ms for the same
  route kept in the lab. Each real Internet hop cost about 165 ms, where the
  data alone needs about 60.
- Main server switched off: the gateways noticed in 12 to 13 s, all 40 affected
  members registered with another gateway within 35 s, and the links came back
  6 to 9 s after the server returned.
- Nine people walked out of range for 150 s: their gateways dropped them after
  85 to 91 s. On return all 9 registered again within 10 s, and messages
  reached them again 10 to 70 s later. One radio link between two of them never
  came back.

## 4. Ring networks, 296 devices, 24 and 25 November

Ten villages, five on the laptop and five on the server.

| | Ring-1 | Ring-2 |
|---|---|---|
| Gateways | 10, one per village, in a ring | 28, plus 27 random shortcuts |
| Links across the real Internet | 2 | 17 |
| All gateways knew all 296 users after | 5 min 12 s to 6 min 43 s | 3 min 31 s to 5 min 24 s |
| Messages arrived | 100 of 100, 96 within 1 s | 100 of 100, 89 within 1 s |
| Data over the real Internet, first 6 minutes or so | 4.6 MB | 24 MB |

- More gateways made the network form about a minute and a half faster.
- In ring-2 a message's time depended on how many times its route crossed the
  real Internet: 0.12 s with none, up to 1.02 s with four. qaul picks the route
  with the fewest hops and counts an Internet hop the same as a local one, so a
  shortcut can send a message out to the server and back. Two villages both on
  the laptop went from 0.23 s in ring-1 to 1.02 s in ring-2.
- The server half was slower than the laptop half in both runs: inside one
  village, 0.44 s against 0.11 s in ring-1. The cause is still open.
- No village's private information reached another village in either run.

## 5. Data use per device, 3 December

The 109-device world again, lab only, with every device counting the routing
data it sends and receives. Ten quiet minutes after the network formed:

| | Sends | Receives |
|---|---|---|
| Normal device, typical | 59 B/s (212 KB an hour) | 45 B/s (163 KB an hour) |
| Gateway, typical | 14 B/s | 42 B/s |
| of which over the Internet | 4 B/s | 18 B/s |

- Devices in bigger communities pass on more: 108 B/s sent in the town of 40,
  23 B/s in the hamlet of 6.
- While the network forms, devices use about 4 times as much, mostly fetching
  each other's profiles.
- The counters showed waste: when a gateway's member list changed, devices
  often sent the whole list instead of the changes. Fixed on 3 December. The
  extra traffic when a gateway drops out fell by about two thirds, from 146 to
  170 KB to 46 to 60 KB across the whole network.
- These counts leave out the cost of carrying each message, about 900 bytes.
  Adding it as an estimate, a typical device uses about 2.9 KB/s, and a
  gateway's Internet link about 26 MB a day (57 MB for the busiest).

## 6. One big radio network, 220 devices, 15 December

A first try at the 1,000-device world, on the server and the laptop only: 364
devices. On the server, a city of 220 devices formed one radio network, each
device with up to 4 radio neighbours. Two of them were 15.5 devices apart on
average, and up to 35.

The city never formed. Six minutes after it started, before any Internet link
was up, the server was overloaded: load 105 on 20 cores, then 406, then 665.
Its devices wrote 2.4 GB of logs a minute. The laptop's 140 devices were fine.
A first try on 13 December, with 250 devices in one radio network, ended the
same way. Its logs were not checked for this.

The cause is a bug in qaul: inside the city, routes went in circles. For
almost every device, following the route toward it from the other devices led
round a loop of 2 to 16 devices, never reaching it.

| Whole city, 10 seconds | 05:29, before the overload | 05:40 |
|---|---|---|
| Messages passed on | 496,134 | 1,079,805 |
| Went round a loop | 82% | 99% |
| Reached the device they were for | 7% | 0% |

- Devices ask each other for their profiles. Almost every request went round a
  loop, was thrown away by qaul's guard against loops, and was asked again 5 s
  later. That endless asking overloaded the server.
- Chat messages use the same routes, so they would have gone in circles too.
- The laptop's villages, up to 30 devices, ran the same build and had no loops.
- Why the routes form loops is not known yet.
- One run. Its full logs were deleted on 16 December. The forwards from the two
  10-second windows in the table, and the script that found the loops, were
  kept.

## What still needs work

Fixes for 1 to 4 are planned and were checked against the routing spec. None is
built yet.

1. About 900 bytes of overhead per message, because each one opens and closes
   its own connection, confirmed by a packet capture. This is most of v2's
   extra data, and probably most of the 165 ms per Internet hop.
2. The list of who is reachable through which gateway moves in one-minute
   steps, so it takes 2 to 4 minutes to complete on the larger networks.
3. After a gateway gets its Internet back, its community takes 66 to 79 s to
   be reachable again, because its members redo their registration.
4. A burst of profile fetches at start: 29 MB in 25 s on the 151-device
   network, with 4,378 timeouts.
5. Route choice ignores Internet delay (ring-2).
6. Group posts were unreliable on networks of more than 9 devices. v2 does not
   touch that code and it has not been retested.
7. The server half of the lab runs slower than the laptop half, cause unknown.
8. Routes go in circles in a radio network of 220 devices (section 6), cause
   unknown. It may also be behind the profile-fetch timeouts in 4. Until it is
   fixed, the 1,000-device test splits big radio networks into districts.

Not tested yet: real phones and Bluetooth, a link in the ring breaking, and
repeats of the runs that were done only once.
