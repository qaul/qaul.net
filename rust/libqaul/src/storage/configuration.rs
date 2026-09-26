// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! # Configuration
//!
//! **Configure qaul via a config file, or from the command-line.**
//!
//! On the first startup a `config.yaml` file is saved.
//! It can be configured and will be read on the next startup.
//! All options are configurable from the command-line too.

use config::{Config, File};
use serde::{Deserialize, Serialize};
use std::{
    fs,
    path::Path,
    sync::{RwLock, RwLockReadGuard, RwLockWriteGuard},
};

/// Instance-based configuration state.
/// Replaces the global CONFIG static for multi-instance use.
pub struct ConfigurationState {
    /// Configuration inner state.
    pub inner: RwLock<Configuration>,
}

impl ConfigurationState {
    /// Create a new ConfigurationState with default configuration.
    pub fn new() -> Self {
        Self {
            inner: RwLock::new(Configuration::default()),
        }
    }

    /// Create from an existing Configuration.
    pub fn from_config(config: Configuration) -> Self {
        Self {
            inner: RwLock::new(config),
        }
    }
}

/// Configuration of the local Node
///
/// Here the keys and identity are stored
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct Node {
    pub initialized: u8,
    pub id: String,
    pub keys: String,
}

impl Default for Node {
    fn default() -> Self {
        Node {
            initialized: 0,
            id: String::from(""),
            keys: String::from(""),
        }
    }
}

/// LAN Connection Module
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct Lan {
    pub active: bool,
    pub listen: Vec<String>,
}

impl Default for Lan {
    fn default() -> Self {
        Lan {
            active: true,
            listen: vec![
                String::from("/ip4/0.0.0.0/udp/0/quic-v1"),
                String::from("/ip4/0.0.0.0/tcp/0"),
                String::from("/ip6/::/udp/0/quic-v1"),
                String::from("/ip6/::/tcp/0"),
            ],
        }
    }
}

#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct InternetPeer {
    pub address: String,
    pub name: String,
    pub enabled: bool,
}

/// Internet Overlay Connection Module
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct Internet {
    pub active: bool,
    pub peers: Vec<InternetPeer>,
    pub do_listen: bool,
    pub listen: Vec<String>,
}

impl Default for Internet {
    fn default() -> Self {
        let port: u16 = 0;
        // allow unused_variable needed for android
        #[allow(unused_variables)]
        let listen_ipv4_quic: String = format!("/ip4/0.0.0.0/udp/{}/quic-v1", port);
        #[allow(unused_variables)]
        let listen_ipv4: String = format!("/ip4/0.0.0.0/tcp/{}", port);
        #[allow(unused_variables)]
        let listen_ipv6_quic: String = format!("/ip6/::/udp/{}/quic-v1", port);
        #[allow(unused_variables)]
        let listen_ipv6: String = format!("/ip6/::/tcp/{}", port);

        Internet {
            active: true,
            peers: vec![
                InternetPeer {
                    address: String::from("/ip4/144.91.74.192/udp/9229/quic-v1"),
                    name: String::from("qaul Community Node [IPv4]"),
                    enabled: false,
                },
                InternetPeer {
                    address: String::from("/ip6/2a02:c207:3004:3887::1/udp/9229/quic-v1"),
                    name: String::from("qaul Community Node [IPv6]"),
                    enabled: false,
                },
            ],
            do_listen: false,
            #[cfg(any(target_os = "android", target_os = "ios"))]
            listen: vec![
                String::from("/ip4/0.0.0.0/udp/9229/quic-v1"),
                String::from("/ip4/0.0.0.0/tcp/9229"),
                String::from("/ip6/::/udp/9229/quic-v1"),
                String::from("/ip6/::/tcp/9229"),
            ],
            #[cfg(not(any(target_os = "android", target_os = "ios")))]
            listen: vec![listen_ipv4_quic, listen_ipv4, listen_ipv6_quic, listen_ipv6],
        }
    }
}

/// local user accounts that are stored on this node
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct UserAccount {
    pub name: String,
    pub id: String,
    pub keys: String,
    pub password_hash: Option<String>,
    pub password_salt: Option<String>,
    pub session_token: Option<String>,
    pub storage: StorageOptions,
}

impl Default for UserAccount {
    fn default() -> Self {
        UserAccount {
            name: String::from(""),
            id: String::from(""),
            keys: String::from(""),
            password_hash: None,
            password_salt: None,
            session_token: None,
            storage: StorageOptions::default(),
        }
    }
}

/// BLE Connection Module
///
/// `active` mirrors `lan.active` and `internet.active`: it is the
/// persisted enabled/disabled flag for the BLE transport. Changes
/// made through the Transports RPC (or the `qaul-cli transports`
/// commands) write back to this field so the choice survives a
/// daemon restart.
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct Ble {
    pub active: bool,
    /// Address of the Bluetooth adapter to use, e.g. "8A:88:4B:E0:A6:F4".
    /// If empty (the default, also when missing from config.yaml) it means use the first adapter.
    #[serde(default)]
    pub device_id: String,
}

impl Default for Ble {
    fn default() -> Self {
        Ble { active: true, device_id: String::from("") }
    }
}

/// Debugging Configuration Options
///
/// The following options can be configured:
///
/// * logging to file
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct DebugOption {
    pub log: bool,
}

impl Default for DebugOption {
    fn default() -> Self {
        DebugOption { log: false }
    }
}

/// Metrics Configuration Options
///
/// `enabled` is unset until a user or client chooses. While unset,
/// the startup default decides: clients pass `metrics = "true"` in
/// their default configs (qauld, qaul-cli), everything else is off.
#[derive(Debug, Deserialize, Clone, Serialize, Default)]
pub struct MetricsOption {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub enabled: Option<bool>,
}

/// Routing Configuration Options
///
/// The following options can be configured:
/// All units are second
/// because rtt is measured as micro seconds
/// * routing options
#[derive(Debug, Deserialize, Clone, Serialize)]
#[serde(default)]
pub struct RoutingOptions {
    //Sending the table every 10 seconds to direct neighbours.
    pub sending_table_period: u64,
    //Pinging every neighbour all 5 seconds.
    pub ping_neighbour_period: u64,
    //Hop count penalty.
    pub hop_count_penalty: u64,
    //How long a route is stored until it is removed.
    pub maintain_period_limit: u64,
    //How long to wait for a single ping reply before counting it as failed.
    pub ping_timeout: u64,
    pub neighbour_ping_failures: u32,
}

impl Default for RoutingOptions {
    fn default() -> Self {
        RoutingOptions {
            sending_table_period: 10,   //10 seconds, unit seconds
            ping_neighbour_period: 5,   //5  seconds, unit: seconds
            hop_count_penalty: 10,      //10 seconds, unit: second
            maintain_period_limit: 300, //5min, unit: second
            ping_timeout: 5,            //5  seconds, unit: seconds
            neighbour_ping_failures: 2, //count, not a duration
        }
    }
}

/// Crypto session rotation configuration.
///
/// Controls when qaul re-runs the Noise KK handshake between two
/// peers.
///
/// Rotation is **clock-free**: the decision to rotate is by message
/// volume only (never wall-clock), and the previous session is
/// retired by draining its in-flight traffic by nonce (never by a
/// grace timer). See `docs/protocols/Noise-Session-Rotation.md`.
///
/// Defaults are `enabled: false` — rotation ships dormant and is
/// opted in per node.
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct CryptoRotation {
    /// Master switch. When `false` no rotation triggers fire and
    /// no `RotateHandshakeFirst` frames are sent.
    pub enabled: bool,
    /// Volume trigger: rotate once this many messages have been
    /// carried by the session in either direction (outbound
    /// `index_nonce_out` or inbound `highest_index_nonce_in`).
    pub volume_messages: u64,
}

impl Default for CryptoRotation {
    fn default() -> Self {
        CryptoRotation {
            enabled: false,
            volume_messages: 1 << 20, // 2^20 ≈ 1,048,576
        }
    }
}

/// Routing Configuration Options for new router
///
/// The following options can be configured:
/// All time units are in seconds
#[derive(Debug, Deserialize, Clone, Serialize)]
#[serde(default)]
pub struct RoutingV2Options {
    /// time for each node's own self-entry origin update
    pub origin_interval_time: u64,
    /// interval at which a node batches updates to its neighbours
    pub relay_interval: u64,
    ///tTime without a fresh-seq update before a routing entry is removed and its index released
    pub route_expiry_ms: u64,
    /// time after an index slot is released before the allocator rebinds it to a different target
    pub idx_cooldown: u64,
    /// circcular distance above which an incoming seq num is treated as a reboot instead of
    /// normal advance
    pub reboot_for_seq_num: u16,
    /// absolute expiry on a delegation entry
    pub delegation_ttl: u64,
    /// interval at which a delegating user re-issues a fresh delegation entry
    pub delegation_referesh: u64,
    /// min interval between origin `manifest_version` bumps
    pub manifest_rate_limit: u64,
    /// time before another MANIFEST_REQUEST ccan be requested with another neighbour
    pub manifest_request_timeout: u64,
    /// how long a management req waits for its response before retry
    pub management_request_timeout: u64,
    /// max MANIFEST_REQUESTs a node may send per second, per neighbour
    pub manifest_request_rate: u32,
    /// max manifest responses a node may emit per second, per neighbour
    pub manifest_serve_rate: u32,
    /// Per-origin delta-log record cap (§10.9).
    pub delta_log_cap: usize,
    /// enable using the v2 router or stick to v1
    pub enabled: bool,
}

impl Default for RoutingV2Options {
    fn default() -> Self {
        RoutingV2Options {
            origin_interval_time: 10,
            relay_interval: 1,
            route_expiry_ms: 35_000,
            idx_cooldown: 60,
            reboot_for_seq_num: 100,
            delegation_ttl: 21600,
            manifest_rate_limit: 60,
            delegation_referesh: 10800,
            manifest_request_timeout: 10,
            management_request_timeout: 5,
            manifest_request_rate: 4,
            manifest_serve_rate: 4,
            delta_log_cap: 4096,
            enabled: false,
        }
    }
}

/// Storage Configuration Options
///
/// The following options can be configured:
/// size_total units are MB
/// * storage options
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct StorageOptions {
    //storage node users
    pub users: Vec<String>,
    //Sending the table every 10 seconds to direct neighbours.
    pub size_total: u32,
    // Whether this node accepts DTN V2 custody requests
    #[serde(default)]
    pub dtn_v2_custody_enabled: bool,
}

impl Default for StorageOptions {
    fn default() -> Self {
        StorageOptions {
            users: vec![],
            size_total: 1024, //1024 MB
            dtn_v2_custody_enabled: false,
        }
    }
}

/// Handshake-extras configuration.
///
/// Controls whether the initiator may queue extra encrypted chat
/// payloads on top of KK msg 1 while the responder is still offline,
/// and the bounds on that queue. See
/// `docs/proposals/Handshake-Extras-During-Session-Creation.md`.
///
/// Defaults are conservative: `enabled = false`, so a node that
/// upgrades to a build containing this code keeps producing exactly
/// one ciphertext per handshake leg until an operator opts in.
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct HandshakeExtras {
    /// Master switch. When false the initiator's `HalfOutgoing`
    /// branch falls back to its pre-feature behaviour and frames of
    /// type `HandshakeExtraPayload` are silently dropped on receive.
    pub enabled: bool,
    /// Maximum number of pre-completion frames a single session may
    /// carry. Bounds responder-side bitmap size and protects
    /// against a sender flooding a stuck handshake.
    pub max_pre_messages: u32,
    /// Maximum aggregate ciphertext bytes a single session may
    /// accumulate under extras. Soft cap; the initiator falls back
    /// to opening a fresh session once exceeded.
    pub max_pre_bytes: u64,
    /// How long an orphan extra (one whose matching KK msg 1 has
    /// not yet been seen) may sit in the responder's orphan buffer
    /// before being dropped.
    pub orphan_ttl_seconds: u64,
    /// How long the initiator will keep a `HalfOutgoing` session
    /// alive waiting for KK msg 2 to arrive. After this, the
    /// session and any queued extras are zeroised.
    pub pre_completion_deadline_seconds: u64,
}

impl Default for HandshakeExtras {
    fn default() -> Self {
        // Defaults match the proposal's "Limits" section.
        HandshakeExtras {
            enabled: false,
            max_pre_messages: 64,
            max_pre_bytes: 1 << 20, // 1 MiB
            orphan_ttl_seconds: 24 * 3600,
            pre_completion_deadline_seconds: 7 * 24 * 3600,
        }
    }
}

/// Configuration Structure of libqaul
///
/// This structure contains the entire configuration of libqaul.
#[derive(Debug, Deserialize, Clone, Serialize)]
pub struct Configuration {
    pub node: Node,
    pub lan: Lan,
    pub internet: Internet,
    /// BLE transport configuration. `#[serde(default)]` so existing
    /// `config.yaml` files (which predate this section) load with
    /// the conservative default of `active: true` rather than failing
    /// to deserialize.
    #[serde(default)]
    pub ble: Ble,
    pub user_accounts: Vec<UserAccount>,
    pub debug: DebugOption,
    pub routing: RoutingOptions,
    /// Handshake-extras feature config. Marked `#[serde(default)]`
    /// so existing `config.yaml` files (which predate this section)
    /// continue to load with the conservative defaults.
    #[serde(default)]
    pub handshake_extras: HandshakeExtras,
    #[serde(default)]
    pub crypto_rotation: CryptoRotation,
    #[serde(default)]
    pub v2_routing: RoutingV2Options,
    /// Node instrumentation. `#[serde(default)]` so existing
    /// `config.yaml` files (which predate this section) load unset.
    #[serde(default)]
    pub metrics: MetricsOption,
}

impl Default for Configuration {
    fn default() -> Self {
        Configuration {
            node: Node::default(),
            lan: Lan::default(),
            internet: Internet::default(),
            ble: Ble::default(),
            user_accounts: Vec::new(),
            debug: DebugOption::default(),
            routing: RoutingOptions::default(),
            handshake_extras: HandshakeExtras::default(),
            crypto_rotation: CryptoRotation::default(),
            v2_routing: RoutingV2Options::default(),
            metrics: MetricsOption::default(),
        }
    }
}

/// Configuration implementation of libqaul
impl Configuration {
    /// Load or create configuration from a path (instance-based, no global state)
    ///
    /// This is the new API for creating Configuration instances without global state.
    /// Use this when creating a `StorageModule` or `Libqaul` instance.
    pub fn load_or_create(storage_path: &str) -> Configuration {
        let path = Path::new(storage_path);
        let config_path = path.join("config.yaml");

        // A present-but-unparseable config must NOT be silently discarded: the
        // default path regenerates the node identity and drops every user
        // account (see `Node::new`, which regenerates when `initialized == 0`).
        // Rename the bad file aside so the identity/accounts stay recoverable,
        // then start with defaults. A genuinely missing file is normal first run.
        let backup_corrupt = |reason: &str| {
            if config_path.exists() {
                let backup = path.join("config.yaml.corrupt");
                match fs::rename(&config_path, &backup) {
                    Ok(()) => log::error!(
                        "config {} — preserved corrupt file at {:?}, using defaults",
                        reason,
                        backup
                    ),
                    Err(re) => log::error!(
                        "config {} — could NOT back up corrupt config to {:?}: {}",
                        reason,
                        backup,
                        re
                    ),
                }
            } else {
                log::error!("no configuration file found, creating one.");
            }
        };

        match Config::builder()
            .add_source(File::with_name(&config_path.to_str().unwrap()))
            .build()
        {
            // Missing file OR present-but-malformed (e.g. truncated by an
            // interrupted write) both surface as a build error.
            Err(e) => {
                backup_corrupt(&format!("unparseable: {}", e));
                Configuration::default()
            }
            Ok(c) => match c.try_deserialize::<Configuration>() {
                Ok(config) => config,
                Err(e) => {
                    backup_corrupt(&format!("failed to deserialize: {}", e));
                    Configuration::default()
                }
            },
        }
    }

    /// Save configuration to a specific path (instance-based)
    pub fn save_to_path(&self, storage_path: &str) {
        // create yaml configuration format
        let yaml = match serde_yaml_ng::to_string(self) {
            Ok(y) => y,
            Err(e) => {
                log::error!("could not encode configuration to YAML: {}", e);
                return;
            }
        };

        // create path to config file
        let path = Path::new(storage_path);
        let config_path = path.join("config.yaml");
        let tmp_path = path.join("config.yaml.tmp");

        log::trace!("Writing to Path {:?}, {:?}", path, config_path);

        // Atomic write: write to a temp file, then rename it over the real one.
        // A crash / kill / disk-full mid-write can otherwise leave config.yaml
        // truncated, which fails to parse on next boot and (previously) reset the
        // whole config to defaults — permanently destroying the node identity and
        // all user accounts. `rename` is atomic, so config.yaml is always either
        // the old or the new complete file, never a partial one.
        if let Err(e) = fs::write(&tmp_path, yaml) {
            log::error!("could not write config temp file {:?}: {}", tmp_path, e);
            return;
        }
        if let Err(e) = fs::rename(&tmp_path, &config_path) {
            log::error!("could not persist config to {:?}: {}", config_path, e);
            let _ = fs::remove_file(&tmp_path);
        }
    }

    /// Initialize configuration, loading from disk into QaulState.
    pub fn init(state: &crate::QaulState) {
        // create configuration path
        let path_string = super::Storage::get_path(state);
        let config = Self::load_or_create(&path_string);

        // put configuration into QaulState
        let mut cfg = state.config.inner.write().unwrap();
        *cfg = config;
    }

    /// Install an arbitrary `Configuration` for tests that need
    /// `Configuration::get()` to return something deterministic
    /// without touching the filesystem.
    ///
    /// The `InitCell` is write-once: subsequent calls are no-ops and
    /// the first-installed config stays. Returns `true` when this
    /// call was the one that installed the config.
    /// Load a configuration file for upgrading purposes
    ///
    /// This function is only to be used for the upgrading procedure.
    /// Libqaul uses the `init()` function to load and initialize the configuration!
    pub fn load(path: &str) -> Option<Configuration> {
        if let Ok(c) = Config::builder().add_source(File::with_name(path)).build() {
            match c.try_deserialize::<Configuration>() {
                Ok(config) => return Some(config),
                Err(e) => {
                    log::error!("failed to deserialize configuration at {}: {}", path, e);
                    return None;
                }
            }
        }
        None
    }

    /// lend configuration for reading
    pub fn get<'a>(state: &'a crate::QaulState) -> RwLockReadGuard<'a, Configuration> {
        let config = state.config.inner.read().unwrap();
        config
    }

    /// get user account
    pub fn get_user(state: &crate::QaulState, user_id: String) -> Option<UserAccount> {
        let config = state.config.inner.read().unwrap();
        for user in &config.user_accounts {
            if user.id == user_id {
                return Some(user.clone());
            }
        }
        None
    }

    /// CHANGE: remove this function & save configuration directly via UserAccount
    pub fn update_user_storage(state: &crate::QaulState, user_id: String, opt: &StorageOptions) {
        let mut config = state.config.inner.write().unwrap();
        for i in 0..config.user_accounts.len() {
            if let Some(user) = config.user_accounts.get_mut(i) {
                if user.id == user_id {
                    user.storage = opt.clone();
                    break;
                }
            }
        }
    }

    /// CHANGE: remove this function and save configuration directly via UserAccount
    pub fn update_total_size(state: &crate::QaulState, user_id: String, size: u32) {
        let mut config = state.config.inner.write().unwrap();
        for i in 0..config.user_accounts.len() {
            if let Some(user) = config.user_accounts.get_mut(i) {
                if user.id == user_id {
                    user.storage.size_total = size;
                    break;
                }
            }
        }
    }

    /// lend configuration for writing
    pub fn get_mut<'a>(state: &'a crate::QaulState) -> RwLockWriteGuard<'a, Configuration> {
        let config_mutable = state.config.inner.write().unwrap();
        config_mutable
    }

    /// Enable/disable logging to file for debugging
    pub fn enable_debug_log(state: &crate::QaulState, enable: bool) {
        let mut config_mutable = state.config.inner.write().unwrap();
        config_mutable.debug.log = enable;
    }

    /// Check if logging to file for debugging is enabled
    pub fn get_debug_log(state: &crate::QaulState) -> bool {
        let config_mutable = state.config.inner.read().unwrap();
        config_mutable.debug.log
    }

    /// Persist the metrics collection choice.
    /// Only writes `config.yaml` when the choice changed.
    pub fn set_metrics_enabled(state: &crate::QaulState, enabled: bool) {
        {
            let mut config_mutable = state.config.inner.write().unwrap();
            if config_mutable.metrics.enabled == Some(enabled) {
                return;
            }
            config_mutable.metrics.enabled = Some(enabled);
        }
        Self::save(state);
    }

    /// Returns true/false whether this node has been initialized,
    /// or needs to be created for the first time.
    pub fn is_node_initialized(state: &crate::QaulState) -> bool {
        let config = state.config.inner.read().unwrap();
        if config.node.initialized == 0 {
            return false;
        }
        true
    }

    /// Save current configuration to config.yaml file
    pub fn save(state: &crate::QaulState) {
        let config = &state.config.inner;

        // create yaml configuration format
        let yaml = serde_yaml_ng::to_string(config).expect("Couldn't encode into YAML values.");

        // create path to config file
        let path_string = super::Storage::get_path(state);
        let path = Path::new(path_string.as_str());
        let config_path = path.join("config.yaml");

        log::trace!("Writing to Path {:?}, {:?}", path, config_path);

        fs::write(config_path.clone(), yaml)
            .expect(&format!("Could not write config to {:?}.", config_path));
    }
}

#[cfg(test)]
mod tests {
    use super::Configuration;
    use std::fs;

    // A present-but-unparseable config must be preserved (backed up), not
    // silently discarded — otherwise the default path regenerates the node
    // identity and drops every user account (permanent data loss).
    #[test]
    fn corrupt_config_is_backed_up_not_silently_lost() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().to_str().unwrap();
        let cfg_path = dir.path().join("config.yaml");
        // valid YAML but wrong shape -> fails to deserialize into Configuration
        let garbage = b"unexpected_field: 123\n";
        fs::write(&cfg_path, garbage).unwrap();

        let cfg = Configuration::load_or_create(p);
        // the node can still start on defaults
        assert_eq!(cfg.node.initialized, 0);
        // ...but the original file is preserved for recovery, not discarded
        let backup = dir.path().join("config.yaml.corrupt");
        assert!(backup.exists(), "corrupt config must be backed up");
        assert_eq!(fs::read(&backup).unwrap(), garbage);
    }

    // save must be atomic (temp file + rename, no partial leftover) and
    // round-trip the node identity, so an interrupted write can't truncate
    // config.yaml.
    #[test]
    fn save_is_atomic_and_round_trips() {
        let dir = tempfile::tempdir().unwrap();
        let p = dir.path().to_str().unwrap();
        let mut cfg = Configuration::default();
        cfg.node.initialized = 1;
        cfg.node.id = "test-node-id".to_string();
        cfg.save_to_path(p);

        assert!(
            !dir.path().join("config.yaml.tmp").exists(),
            "temp file must be renamed away"
        );
        assert!(dir.path().join("config.yaml").exists());

        let loaded = Configuration::load_or_create(p);
        assert_eq!(loaded.node.initialized, 1);
        assert_eq!(loaded.node.id, "test-node-id");
    }
}
