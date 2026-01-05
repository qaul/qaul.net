# Configurable Multicast Communication Channels

Transport independent, topology aware configurable multicast communication channel protocol.
The communication channels are subscription based.
The protocol is optimized for large multi-transport mesh networks and therefore
differs from pure Internet overlay P2P gossip protocols.
The protocol has multiple sub protocols.
This Document describes them.

## Channel Definition

A communication channel is a publish/subscribe gossip messaging channel,
which is specified via a manifest.
Each channel is bound to a user identity, it can be transferred though.

- Every user can publish channels
- Each channel has a manifest, that defines it capabilities.
- Each channel is bound to the cryptographic identity of a user

### Channel Manifest

Each channel has a signed and versioned manifest, that

- protocol version
- manifest version
- channel ID
  - 8 Byte qaul user ID
  - random 8 Byte channel ID
- channel name
- channel description
- channel type:
  - messaging channel
  - spam & network protection channel
- who can post?
  - public messaging channel
  - only authorized identities
    - list of authorized identities
- synchronization time: 15 minutes, 30 minutes, 1 hour, 2 hours, 4 hours, 12 hours, 1 day, 1 week, 1 month

## Channel Announcement and Subscription Protocol

Channel Announcement

- When a node initiates a new connection, it sends out a channel subscription announcement to all neighbours with a 3 hop horizon

Channel Subscription / Mesh Building

- each node that received a channel subscription announcement, checks if the user subscribes to this channel
  - if yes: it sends a join message
  - if no: it forwards the message to all it's neighbours, until the hop count is 0

## New Channel Discovery Protocol

- Get Channel Info protocol
  - each node remembers the channel advertisements seen and who sent them.
  - when a user want's to know what channels are around,
    the user who want's to know sends an info info request message to the advertiser
  - Problem: we don't have node routing in the local sphere
    - options: 
      - the node just takes the user that subscribed to it
        - if multiple users on a node subscribed to it, it takes the one with the lower ID
        - the other one is automatically subscribed to this one
      - we use a special routing protocol independent protocol
        - which just knows the next node and sends it there
        - each node knows all the available channels and keeps tracks of them?
          - would be quite the overhead

## Channel Messaging 

Each receiver does the following

- is the user allowed to publish in this channel?
- is the message correctly signed?
- schedule the information for further sending to other neighbours.


## Synchronization

Missed messages in the Channels can be synchronized retrospectively.
How long back a channel is synchronized is defined in the manifest of the channel.
Authoritative channels can be completely synchronized.
In open channels the synchronization is limited.

## References

This protocol builds on the following papers

- [HyParView](https://asc.di.fct.unl.pt/~jleitao/pdf/dsn07-leitao.pdf)
- [Epidemic Broadcast Trees](https://www.dpss.inesc-id.pt/~ler/reports/srds07.pdf)
- [Range-Based Set Synchronization](https://github.com/AljoschaMeyer/rbsr_short/blob/main/main.pdf)

