# Channel Manifest

## Definition

Every channel manifest contains the following information

- channel ID
- channel type
- Distribution
  - type: who is allowed to post: everyone | only people in the list (text feedback allowed | emoticon feedback allowed | no feedback allowed)
  - list of users allowed to post
- Synchronization type:
  how long are the messages to synchronize?
  0 = don't synchronize, max = always sync
- manifest version number
- manifest version creation time
- channel name
- owner
  - optional: transferred ownership
- description

## Channel ID

- length: 8 Bytes?, 16 Bytes?

### Option 1

The channel ID is bound to the user ID as a hash over the following fields:

- channel type
- creator ID
- seed number or time of creation

### Option 2

The channel ID is a concatenation of the following parts:

- channel type
- 8 Bytes of the user ID
- freely chosen channel number

## Channel Types

At the moment there are the following types planned:

- message
  - A message channel for text messages
- spam & network protection channel

## Channel Distribution Type

Is the channel a 

## Distribution Logic

Every new manifest is sent actively as a channel message.

How can we inform users of a new manifest version?
Ideas:

- each message could contain the channel version
- what if the channel version in the message is too old?
  - can the sender be informed? by whom?
  - if we send an inform message, every single user that handles the message and has the new manifest would react ...
  - the channel version number could be sent when synching channels

## Channel Validity Check

check if channel is valid.

user needs:

- channel manifest
- user manifest of creator
