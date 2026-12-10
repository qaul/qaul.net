// Copyright (c) 2026 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

use crate::constants::L2CAP_MAX_MESSAGE_BYTES;

/// Encode message for l2cap transport: Message Length (4 bytes) + Message
pub fn encode(message: &[u8]) -> Vec<u8> {
    let len = message.len() as u32;
    let len_bytes = len.to_be_bytes();
    let mut encoded = Vec::with_capacity(message.len()+4);
    encoded.extend_from_slice(&len_bytes);
    encoded.extend_from_slice(&message);
    encoded
}

/// A frame announced a length of 0 or over L2CAP_MAX_MESSAGE_BYTES. The stream will be out of step for good
/// so the caller must close the channel.
#[derive(Debug, PartialEq)]
pub struct BadLength(pub u32);

/// Turns L2CAP stream bytes back into messages. Bytes arrive in any size pieces, so a partial
/// frame waits in the `buffer` until the rest comes.
pub struct Decoder {
    buffer: Vec<u8>,
}

impl Decoder {
    pub fn new() -> Self {
        Self {
            buffer: Vec::new()
        }
    }

    /// Add received bytes to buffer, get back every message they complete.
    pub fn push(&mut self, bytes: &[u8]) -> Result<Vec<Vec<u8>>, BadLength> {
        self.buffer.extend_from_slice(bytes);
        let mut messages = Vec::new();
        loop {
            if self.buffer.len() < 4 {
                break;
            }
            let len = u32::from_be_bytes(self.buffer[..4].try_into().unwrap()) as usize;
            // Checked before waiting for the bytes, so a fake huge length can't make us buffer forever.
            if len == 0 || len > L2CAP_MAX_MESSAGE_BYTES {
                return Err(BadLength(len as u32));
            }
            if self.buffer.len() < 4 + len {
                break;
            }
            messages.push(self.buffer[4..4 + len].to_vec());
            self.buffer.drain(..4 + len);   // the length and the message, the next frame now starts at 0
        }
        Ok(messages)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encode_puts_the_length_first() {
        assert_eq!(encode(b"hi"), vec![0, 0, 0, 2, b'h', b'i']);
    }

    #[test]
    fn one_frame_in_one_push() {
        let mut d = Decoder::new();
        assert_eq!(d.push(&encode(b"hello")), Ok(vec![b"hello".to_vec()]));
    }

    #[test]
    fn frames_split_across_pushes() {
        // The bucket walkthrough: "hi" and "abc", cut at random points.
        let mut d = Decoder::new();
        assert_eq!(d.push(&[0, 0]), Ok(vec![]));
        assert_eq!(d.push(&[0, 2, b'h', b'i', 0]), Ok(vec![b"hi".to_vec()]));
        assert_eq!(d.push(&[0, 0, 3, b'a', b'b', b'c']), Ok(vec![b"abc".to_vec()]));
    }

    #[test]
    fn two_frames_in_one_push() {
        let mut d = Decoder::new();
        let mut bytes = encode(b"one");
        bytes.extend_from_slice(&encode(b"two"));
        assert_eq!(d.push(&bytes), Ok(vec![b"one".to_vec(), b"two".to_vec()]));
    }

    #[test]
    fn a_large_message_round_trips_in_small_pieces() {
        let message: Vec<u8> = (0..70_000).map(|i| i as u8).collect();   // like a 64 KB file chunk
        let mut d = Decoder::new();
        let mut out = Vec::new();
        for piece in encode(&message).chunks(4096) {   // the size Swift reads in
            out.extend(d.push(piece).unwrap());
        }
        assert_eq!(out, vec![message]);
    }

    #[test]
    fn zero_length_is_rejected() {
        let mut d = Decoder::new();
        assert_eq!(d.push(&[0, 0, 0, 0]), Err(BadLength(0)));
    }

    #[test]
    fn a_length_over_the_cap_is_rejected_before_its_bytes_arrive() {
        let mut d = Decoder::new();
        let too_big = (L2CAP_MAX_MESSAGE_BYTES + 1) as u32;
        assert_eq!(d.push(&too_big.to_be_bytes()), Err(BadLength(too_big)));
    }
}