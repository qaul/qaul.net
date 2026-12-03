# Data used by qaul routing v2, per device

3 December 2026. Branch `test/v2-router`.

Every device now counts the routing data it sends and receives. This report
gives those numbers for a normal device and for a gateway, the device that
connects its community to the Internet.

In normal running, a typical device sends 59 bytes per second and receives 45.
A typical gateway sends 14 and receives 42, of which 4 and 18 go over the
Internet.

## What was measured

The test network is the realistic world: 109 simulated devices in a town,
villages and an island, with servers. It ran in a lab on one computer. Of the
109, 96 are normal devices and 8 are community gateways. The rest are 2 servers
and 3 people abroad.

| Run | Date | Code | What happened |
|---|---|---|---|
| 1 | 30 Nov | before the fix | one person walks away and comes back |
| 2 | 1 Dec | before the fix | town gateway T1 leaves and comes back |
| 3 | 1 Dec | before the fix | the same |
| 4 | 3 Dec | after the fix | the same |
| 5 | 3 Dec | after the fix | the same |

The fix is described under "The waste we found". Unless it says otherwise, the
numbers below are from runs 4 and 5, averaged.

The counts are the routing messages themselves. They leave out people's chat
messages and the cost of carrying each message over the network (see
"Estimated total").

"Typical" means the middle device: half use more, half use less.

## Normal running

Ten minutes with nothing happening, after the network had formed.

| | Sends | Receives | Sends per hour | Receives per hour |
|---|---|---|---|---|
| Normal device, typical | 59 B/s | 45 B/s | 212 KB | 163 KB |
| Normal device, lowest to highest | 3 to 129 B/s | 9 to 147 B/s | | |
| Gateway, typical | 14 B/s | 42 B/s | 50 KB | 151 KB |
| Gateway, lowest to highest | 7 to 120 B/s | 25 to 153 B/s | | |
| of which over the Internet, typical gateway | 4 B/s | 18 B/s | 14 KB | 65 KB |

A normal device sends about 1.7 messages per second and receives about 1.5. A
gateway sends about 0.5 and receives about 1. Nearly all of it (99%) is devices
telling their neighbours who can be reached and how.

Runs 1 to 3 gave the same picture: 59 to 60 B/s sent and 46 to 48 B/s received.

### Normal devices, by community

The larger the community, the more each device passes on for others.

| Community | Devices in it, with gateways | Sends | Receives |
|---|---|---|---|
| T, the town | 40 | 108 B/s | 93 B/s |
| V | 20 | 65 B/s | 43 B/s |
| X, joined to Y by radio | 10 | 58 B/s | 47 B/s |
| Y, joined to X by radio | 8 | 50 B/s | 40 B/s |
| W | 12 | 44 B/s | 37 B/s |
| I, the island | 8 | 30 B/s | 27 B/s |
| H | 6 | 23 B/s | 23 B/s |

### Each gateway

| Gateway | Sends, total | Receives, total | Sends over the Internet | Receives over the Internet |
|---|---|---|---|---|
| T1 | 113 B/s | 142 B/s | 5 B/s | 18 B/s |
| T2 | 7 B/s | 54 B/s | 4 B/s | 18 B/s |
| T3 | 8 B/s | 51 B/s | 4 B/s | 17 B/s |
| V1 | 12 B/s | 36 B/s | 8 B/s | 18 B/s |
| V2 | 15 B/s | 35 B/s | 9 B/s | 17 B/s |
| W1 | 28 B/s | 34 B/s | 24 B/s | 21 B/s |
| H1 | 7 B/s | 25 B/s | 4 B/s | 18 B/s |
| X1 | 27 B/s | 49 B/s | 4 B/s | 17 B/s |

T1 stands out, most likely because it sits in the middle of the town with four
radio neighbours and passes on much more. X1 has two, the others one. W1 sends
more over the Internet: it has a second Internet link, to H1, and the hamlet H
gets online through it.

## While the network forms

The first three minutes or so, from switching everything on.

| | Sent in total | Received in total | Sends | Receives |
|---|---|---|---|---|
| Normal device, typical | 40 KB | 41 KB | 207 B/s | 214 B/s |
| Normal device, highest | 226 KB | 221 KB | 1,180 B/s | 1,142 B/s |
| Gateway, typical | 72 KB | 68 KB | 371 B/s | 354 B/s |
| Gateway, highest | 148 KB | 124 KB | 777 B/s | 646 B/s |

That is about 4 times the normal rate for a device. Around 70% of it is devices
fetching each other's profiles (name and keys), mostly when they first meet.

## When a gateway leaves and comes back

T1, the town's main gateway, was cut off for 3 minutes, then let back and
watched for 4 minutes.

| | Run 4 | Run 5 |
|---|---|---|
| T1 gone: extra data sent by the whole network | 46 KB | 60 KB |
| T1 gone: extra for a typical device in the town, sent and received | 3.1 KB | 3.3 KB |
| T1 gone: extra for the most affected device (T.23) | 10.4 KB | 10.7 KB |
| T1 back: extra data sent by the whole network | 16 KB | 15 KB |

"Extra" means above what the same devices use in normal running. The town's
other gateways, which took over T1's members, show it most clearly:

| While T1 was gone (3 minutes) | Sent | Normally in 3 minutes | Received | Normally in 3 minutes |
|---|---|---|---|---|
| T2, took over 15 members | 5.0 KB | 1.3 KB | 11.6 KB | 9.6 KB |
| T3, took over 3 or 4 members | 2.5 KB | 1.4 KB | 10.8 KB | 9.2 KB |

Outside the town, no normal device changed by more than 0.6 KB. Inside it, the
change ran from 11.0 KB less to 10.7 KB more per device. The ones that used less
had fewer updates to pass on while T1 was silent.

## The waste we found, and the fix

The counters showed that when a gateway's member list changed, devices often
sent the whole list instead of only the changes. It was a one-line mistake. The
fix was committed on 3 December.

Runs 2 and 5 match closely, and so do runs 3 and 4: the same kind of change
before and after the fix.

| T1 gone, 3 minutes | Run 2, before | Run 5, after | Run 3, before | Run 4, after |
|---|---|---|---|---|
| Whole lists sent to devices that already had an older one | 124 | 0 | 94 | 0 |
| Extra data sent by the whole network | 170 KB | 60 KB | 146 KB | 46 KB |
| Extra for a typical device in the town | 9.3 KB | 3.3 KB | 8.3 KB | 3.1 KB |

The extra traffic is down by about two thirds. Message delivery was the same
before and after.

## Estimated total, with the cost of carrying messages

Every message also costs something to carry: opening a connection for it,
addressing it and confirming it arrived. That was measured once, on 7 November,
at about 905 bytes per message between devices and 548 over the Internet. Used
as an estimate, normal running comes to:

| | Estimate, sent and received together |
|---|---|
| Normal device, typical | about 2.9 KB/s |
| Gateway, Internet side, typical | about 300 B/s, or 26 MB a day |
| Gateway, Internet side, highest (W1) | about 650 B/s, or 57 MB a day |

Almost all of this is the cost per message, not the content. Sending several
messages together would cut it. The estimate leaves out the connections' own
keep-alive messages, and it will be different over Bluetooth.

## What these numbers do not cover

1. Everything ran in a lab. The real-Internet runs come next.
