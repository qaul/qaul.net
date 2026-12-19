// Copyright (c) 2026 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

use bluer::{
    l2cap::Stream,
};
use tokio::{
    io::{AsyncReadExt, AsyncWriteExt}, sync::mpsc
};

use crate::ble::{
    radio::{ PeerKey, RadioEvent},
};

pub(crate) async fn l2cap_channel(
    stream: Stream,
    peer: PeerKey,
    events: mpsc::Sender<RadioEvent>
) {
    let (mut rx, mut tx) = stream.into_split();
    let (outbox, mut outbox_rx) = mpsc::channel(64);
    if events.send(RadioEvent::L2capOpened { peer, outbox }).await.is_err() {
        return;
    }

    // write: in its own task so reads keep flowing during a long write

    let mut writer = tokio::task::spawn_local(async move {
        while let Some(bytes) = outbox_rx.recv().await {
            if let Err(err) = tx.write_all(&bytes).await { 
                log::warn!("L2CAP write to {:?} failed: {}", peer, err);
                break; 
            }  
        }
    });

    // read:  

    let mut buf = [0 as u8; 4096];

    loop {
        tokio::select! {
            read = rx.read(&mut buf) => match read {
                Ok(0) => break,
                Ok(n) => {
                    let bytes = buf[..n].to_vec(); // copies only new bytes, stale ones could exist farther into the buffer
                    if events.send(RadioEvent::L2capBytesReceived { peer, bytes }).await.is_err() {
                        break; // msg_loop is gone
                    }
                }
                Err(err) => {
                    log::warn!("L2CAP read from {:?} failed: {}", peer, err);
                    break;
                }
            },
            _ = &mut writer => break, // write failed, or Running dropped the outbox
        }
    }
    writer.abort(); // if the reader ended first, stops the writer too
    let _ = events.send(RadioEvent::L2capClosed { peer }).await;
}