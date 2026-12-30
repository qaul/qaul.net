# Why the 1,000-device test does not form

Test of 16 December 2026, qaul router v2, commit `088d4cc1`. One full run, and
an earlier attempt the same morning that showed the same slowness.

## In short

- In a world of about 1,000 devices, the gateways still knew only a third to
  two thirds of the people after 40 minutes. The aim is a few minutes. Smaller
  tests formed in 2 to 7 minutes.
- Two parts of the routing protocol that work well for a few hundred people
  do not scale. Both follow from rules in the spec, which I followed as
  written.
- Problem 1: gateways ask the servers for more lists at once than the servers
  are allowed to answer. The servers ignore the rest, and the gateways wait
  10 seconds before asking again.
- Problem 2, the bigger one: a gateway may only use a person's entry once it
  has that person's key, and keys are fetched one person at a time. At this
  size those requests jam the network, and almost none are answered in time.
- Both can be fixed. The small fixes stay within the spec. The fix with the
  biggest effect needs a change to the spec.

## The test

994 simulated devices on four computers: our server (224 devices), a laptop
(140) and two desktop computers (360 and 270). They form communities of up to
75 devices, linked by local radio, such as city districts, parts of a camp,
towns and villages. Each community has one or more gateways with Internet
access. The gateways connect over the real Internet to four servers on our
server, S1 to S4. 100 people abroad are connected over the Internet only.

989 people can be reached. The other 5 live on an island with no gateway, on
purpose.

The world has formed when every gateway knows all 989 people. Until a gateway
knows a person, messages to that person can't be delivered through it.

## What we saw

All four computers were connected at 08:50 UTC. We stopped the test after
40 minutes.

| Devices | People known after 40 minutes, of 989 |
|---|---|
| The four servers | 765 to 849 |
| Gateways on our server | 373 to 520 |
| Gateways on the laptop | 348 to 513 |
| Gateways on the two desktops | 282 to 639 |

For comparison, earlier, smaller tests:

| Test | People | Time until every gateway knew everyone |
|---|---|---|
| 13 December, three computers | 60 | about 2 minutes |
| 15 December, server and laptop | 359 | 7 min 16 s |
| 24 November, ring of villages | 296 | 5 to 7 minutes |

The computers had capacity to spare: the server was about two thirds busy,
the laptop and the desktops a quarter to a half. The devices were waiting,
not working.

## Problem 1: lists are asked for faster than they are answered

Each gateway publishes a signed list of the people in its community. Every
other gateway needs every list, and gets them from the servers.

What happens:
- Once a second, a gateway asks its server for every list it is missing, in
  one request. That can be over 100 lists.
- The server may answer at most 4 lists a second to each gateway. It ignores
  the rest.
- The gateway waits 10 seconds for the ignored lists, then asks again.

So a gateway gets about 4 lists every 10 to 20 seconds, when the rules allow 4
every second. In the test the four servers ignored about 2 of every 3 requests
for lists, more than 100,000 every 5 minutes, for the whole 40 minutes.

Where it comes from in the spec: the spec limits how many requests a device
sends (4 a second), but one request may ask for up to 255 lists (section 8.7).
The server is limited to 4 answers a second and must ignore the rest
(section 8.8). The asker waits 10 seconds before trying again (sections 10.8
and 14). With a dozen lists, as in the smaller tests, this never shows. With
over 100, most of every request is ignored.

## Problem 2: people can't be counted until their key arrives

A list entry says "this person can be reached through me", signed by the
person. Before using an entry, a gateway must check the signature, and for
that it needs the person's key. Keys are not in the lists. The gateway asks
for each person's key separately, one request per person, through the
servers.

By 20 minutes, server S1 already had 988 of the 989 people in its lists, but
could use only 660 of them. The other 328 were waiting for their key. The
gateways were stuck the same way: each had 160 to 480 people in its lists
that it couldn't use, for the whole 40 minutes.

What happened to the key requests, counted over all 994 devices:
- Over 3 million key requests were sent in 40 minutes. Each gateway asked for
  each missing key about 50 times.
- A gateway waits 5 seconds for an answer. Answers that did come back
  typically took 6 to 7 seconds, so they arrived after it had stopped
  waiting.
- About 480,000 answers arrived late (or twice) and were thrown away. Each
  key was then asked for again.
- Each of the four servers was passing on 600 to 800 management messages a
  second, almost all of them key requests and answers.

This feeds itself: slow answers cause more requests, and more requests make
the answers slower.

Where it comes from in the spec:
- A node must get a person's key before it may check anything that person
  signed (section 3.4). An entry that can't be checked yet is kept, but not
  used (section 8.8).
- Keys are fetched through the management channel. The spec designs that
  channel for occasional use: "infrequent and not on any per-second hot
  path", with no delivery guarantee (section 11.2).
- The spec sets a 5-second wait for an answer (section 14), and says nothing
  about how soon or how often to ask again.

In a world of 1,000 people, every gateway needs about 1,000 keys at the
start: well over 100,000 requests, all through the same four servers. That
is the main traffic of the whole network, not occasional use.

The smaller tests passed because there were fewer keys to fetch. Answers came
back within 5 seconds, and the cycle never started.

Two other causes were ruled out:
- Routing loops. They broke an earlier test with one radio network of 220
  devices. Here, with communities of at most 75, there were only 395 loop
  drops in the whole run.
- Gateways without the key. A gateway that receives a request always had the
  key to give.

## Possible solutions

| | Fix | Effect | Spec |
|---|---|---|---|
| 1 | A gateway asks for no more lists than the server will answer: 4 a second | Lists arrive up to 10 times faster | Allowed as written |
| 2 | Keep a key that arrives late. Every key comes with a signature, so it can be checked whenever it arrives | Ends most repeat requests | Not covered by the spec. A small change in qaul |
| 3 | Wait longer before asking again, and longer each time | Stops the flood of repeat requests | Small addition to the spec |
| 4 | Ask for many keys in one request instead of one each | Far fewer messages | Change to the spec |
| 5 | Send each person's key along with the list entry | Removes almost all key requests | Change to the spec. Lists get bigger, about 100 bytes per person |

Fix 5 removes the problem at its root: a gateway gets the list and the keys
to check it in one go. Fixes 1 to 3 are small and can be tested within days.
They may be enough, or they may only move the limit further out.

## What we don't know yet

- Exactly where most key requests get stuck. Our best evidence says most
  reach the right gateway, and the answer is then held up. Each
  management message opens its own connection stream, only a few at a time
  per link, so queues build up on the servers' busy links. This is not yet
  confirmed.
- How far fixes 1 to 3 alone get us. The next test would use the same world,
  with a target: every gateway knows everyone within 5 minutes.

## Suggested next steps

1. Build fixes 1 to 3 and test them on the 359-person world (server and
   laptop), which formed in 7 min 16 s on this build, then on the full
   1,000-device world.
2. Decide on fix 5 based on those results. It needs agreement on a spec
   change.
