# Channel Messages

## Message Structure

- message protocol version
- message Signature = message id
- channel ID
- channel manifest version
- sender ID
- sender index (int): this is a sender specific index number
  and describes the number of messages this sender sent into this channel.
- Message type
- Sent time
- Message payload

## Message Types

Each channel has specific types which are allowed in the channel.

### Channel Administration Messages

Channel Administration Messages can occur in all Channel types

- new channel manifest
- other channel advertisement
  - used for transferring people to other channels or just advertising it
  - contains the channel manifest

### Text Messages

Text occur in the text messaging channels

- text message
- reaction
  - reaction type
    - emoticon reaction
- comment to message (or should this be a reaction type?)

### Spam and Network Protection Messages

Spam and Network Protection Messages only occur in Spam and Network Protection Channels.


## Validity Check

Every node checks the validity of the message at arrival before saving it
and sending it further.

The following things need to be true:

- Channel Manifest present
  (present manifest version >= channel manifest version referenced in the message)
- Sender needs to be allowed to send a message in this channel
- Message Sender Manifest present
- Message signature must be correct
