// Copyright (c) 2021 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! # Upgrade to new version 2.0.0-rc.5
//!
//! Changes to be upgraded:
//!
//! * configuration file: add user authentication fields
//!   - config.user_accounts.password_hash
//!   - config.user_accounts.password_salt
//!   - config.user_accounts.session_token

use libp2p::multiaddr::{Multiaddr, Protocol};
use std::path::{Path, PathBuf};

pub mod old_config;

use crate::storage::configuration::RoutingV2Options;

use super::backup;

/// # Version Upgrade Logic
pub struct VersionUpgrade {}
impl VersionUpgrade {
    /// Upgrade to new Version
    ///
    /// Returns a result, containing a tuple with ( new_version, new_path )
    pub fn upgrade(storage_path: &Path, old_path: &Path) -> Result<(String, PathBuf), String> {
        let version = "2.0.0-rc.5";
        println!("upgrade to version {}", version);
        let new_path = storage_path.join("backup").join(version);

        // cleanup dest
        backup::Backup::remove_folder(&new_path);

        // create dest
        if let Err(_) = std::fs::create_dir(&new_path) {
            return Err("failed to create destinaton folder".to_string());
        }

        // move unchanged contents
        println!("move content");
        if Self::move_content(Path::new(old_path), &new_path) == false {
            return Err("Error moving content".to_string());
        }

        // create new version file
        println!("create version file");
        let path = Path::new(new_path.to_str().unwrap()).join("version");
        if let Err(_) = std::fs::write(path, version) {
            println!("failed to create version file!");
        }

        // update config.yaml
        println!("upgrade config.yaml");
        if !Self::upgrade_config(old_path, &new_path) {
            return Err("configuration upgrade failed".to_string());
        }

        // remove old backup
        backup::Backup::remove_folder(old_path);

        Ok((version.to_string(), new_path))
    }

    /// upgrade config structure
    fn upgrade_config(old_path: &Path, new_path: &Path) -> bool {
        // load old config
        if let Some(old_cfg) =
            old_config::Configuration::load(old_path.join("config.yaml").to_str().unwrap())
        {
            let node = crate::storage::configuration::Node {
                initialized: old_cfg.node.initialized,
                id: old_cfg.node.id.clone(),
                keys: old_cfg.node.keys.clone(),
            };

            // Copy LAN section
            let lan = crate::storage::configuration::Lan {
                active: old_cfg.lan.active,
                listen: old_cfg.lan.listen.clone(),
            };

            // Internet section update
            // change TCP peer addresses to QUIC addresses
            let mut peers: Vec<crate::storage::configuration::InternetPeer> = vec![];
            for peer in &old_cfg.internet.peers {
                match Self::multiaddr_to_quic(&peer.address) {
                    Some(multiaddr) => {
                        peers.push(crate::storage::configuration::InternetPeer {
                            address: multiaddr.to_string(),
                            name: peer.name.clone(),
                            enabled: peer.enabled,
                        });
                    }
                    None => {}
                }
            }
            let internet = crate::storage::configuration::Internet {
                active: old_cfg.internet.active,
                peers,
                do_listen: old_cfg.internet.do_listen,
                listen: old_cfg.internet.listen.clone(),
            };

            // copy user account
            let mut user_accounts: Vec<crate::storage::configuration::UserAccount> = vec![];
            for user in &old_cfg.user_accounts {
                user_accounts.push(crate::storage::configuration::UserAccount {
                    name: user.name.clone(),
                    id: user.id.clone(),
                    keys: user.keys.clone(),
                    password_hash: None,
                    password_salt: None,
                    session_token: None,
                    storage: crate::storage::configuration::StorageOptions {
                        users: user.storage.users.clone(),
                        size_total: user.storage.size_total,
                        dtn_v2_custody_enabled: false,
                    },
                });
            }

            // copy debug configuration
            let debug = crate::storage::configuration::DebugOption {
                log: old_cfg.debug.log,
            };

            // copy routing configuration
            let routing = crate::storage::configuration::RoutingOptions {
                sending_table_period: old_cfg.routing.sending_table_period,
                ping_neighbour_period: old_cfg.routing.ping_neighbour_period,
                hop_count_penalty: old_cfg.routing.hop_count_penalty,
                maintain_period_limit: old_cfg.routing.maintain_period_limit,
                // upgrade path: the ping-failure options postdate this version,
                // so take their defaults.
                ..Default::default()
            };

            // create new configuration structure
            let new_config = crate::storage::configuration::Configuration {
                node,
                lan,
                internet,
                // upgrade path: ble.active didn't exist before this
                // version. Seed with the default of true so the BLE
                // transport keeps starting on upgrade.
                ble: crate::storage::configuration::Ble::default(),
                user_accounts,
                debug,
                routing,
                // upgrade path: handshake_extras did not exist in
                // older configs, so seed with conservative defaults.
                handshake_extras: crate::storage::configuration::HandshakeExtras::default(),
                crypto_rotation: crate::storage::configuration::CryptoRotation::default(),
                v2_routing: RoutingV2Options::default(),
                metrics: crate::storage::configuration::MetricsOption::default(),
            };

            // save new configuration to file
            if let Ok(yaml) = serde_yaml_ng::to_string(&new_config) {
                if let Err(_) = std::fs::write(Path::new(new_path).join("config.yaml"), yaml) {
                    println!("Error: creating config.yaml");
                    return false;
                }
            } else {
                println!("Error: config serialize");
                return false;
            }
            return true;
        } else {
            println!("Error: Configuration can't be loaded");
            false
        }
    }

    /// change TCP multi-address to UDP/QUIC
    fn multiaddr_to_quic(multiaddr_string: &String) -> Option<Multiaddr> {
        let multiaddr: Multiaddr = multiaddr_string.parse().unwrap();
        let components = multiaddr.iter().collect::<Vec<_>>();

        // check if length is long enough to contain all required protocols
        if components.len() < 2 {
            return None;
        }

        // check if it is already a quick protocol
        if components.len() > 2 {
            if components[2] == Protocol::QuicV1 {
                return Some(multiaddr);
            } else {
                return None;
            }
        }

        // change TCP multiaddress to UDP/QuicV1
        match components[1] {
            Protocol::Tcp(port) => {
                let mut quic_address = Multiaddr::empty();
                quic_address.push(components[0].clone());
                quic_address.push(Protocol::Udp(port));
                quic_address.push(Protocol::QuicV1);
                return Some(quic_address);
            }
            _ => return None,
        }
    }

    /// move unchanged content
    ///
    /// TODO: write this function more generic in backup, to only
    /// provide paths of folders and files, that should be ignored by the backup
    fn move_content(old_path: &Path, new_path: &Path) -> bool {
        let mut files: Vec<String> = vec![];
        let mut folders: Vec<String> = vec![];

        for entry_res in std::fs::read_dir(old_path).unwrap() {
            let entry = entry_res.unwrap();
            let file_name_buf = entry.file_name();
            let file_name = file_name_buf.to_str().unwrap();

            if entry.file_type().unwrap().is_dir() {
                if file_name.starts_with(".") {
                    continue;
                }
                let path = String::from(file_name);
                folders.push(path);
            } else {
                if file_name == "version" || file_name == "config.yaml" {
                    continue;
                }
                let path = String::from(file_name);
                files.push(path);
            }
        }

        if super::backup::Backup::move_files(&files, old_path, new_path) == false {
            return false;
        }
        super::backup::Backup::move_folders(&folders, old_path, new_path)
    }
}
