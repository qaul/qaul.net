// Copyright (c) 2023 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.

//! # libqaul
//!
//! Library for qaul

use crossbeam_channel::Receiver;
use filetime::FileTime;
use futures::prelude::*;
use futures::{future::FutureExt, pin_mut, select};
use futures_ticker::Ticker;
use std::collections::BTreeMap;
use std::fs::File;
use std::path::Path;
use std::sync::atomic::Ordering::SeqCst;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};
use tokio::sync::mpsc::UnboundedReceiver;

use crate::node::user_accounts::UserAccounts;
use crate::router_v2::OutboundMsg;
use crate::router_v2::{init::init_router_v2, RouterV2State};
use crate::connections::lan::Lan;
use crate::rpc::authentication::AuthenticationState;
use crate::rpc::sys::SysRpcState;
use crate::rpc::RpcState;
use crate::utilities::filelogger::FileLoggerState;

// crate modules
pub mod api;
pub mod connections;
pub mod metrics;
pub mod node;
pub mod router;
pub mod router_v2;
pub mod rpc;
mod search;
pub mod services;
pub mod storage;
pub mod utilities;

use connections::{
    ble::{Ble, BleTransport},
    internet::Internet,
    transport::{Transport, TransportStatus},
    ConnectionModule, Connections, ConnectionsModule,
};
use node::{Node, NodeModule};
use router::{info::RouterInfo, Router, RouterModule};
use rpc::sys::Sys;
use rpc::{Rpc, RpcModule};
use services::messaging::Messaging;
use services::ServicesModule;
use storage::StorageModule;
use utilities::filelogger::FileLogger;
use utilities::timestamp::Timestamp;
use utilities::upgrade;

/// Top-level state container that owns all instance-based state.
///
/// `Libqaul` owns this via `Arc<QaulState>`. All event-loop handlers
/// and RPC dispatch functions receive `&QaulState` instead of reaching
/// into global statics.
pub struct QaulState {
    /// Router state (routing tables, neighbours, flooder, scheduler, etc.)
    /// Wrapped in RwLock because QaulState is created before Router::init()
    /// populates the real state.
    pub router: std::sync::RwLock<Arc<router::RouterState>>,
    pub router_v2: std::sync::RwLock<Option<Arc<RouterV2State>>>,
    /// Services state (messaging, feed, chat, crypto, groups, dtn)
    pub services: services::ServicesState,
    /// User accounts state
    pub user_accounts: node::user_accounts::UserAccountsState,
    /// Authentication state (challenge-response sessions)
    pub auth: AuthenticationState,
    /// RPC channel state (external ↔ libqaul channels)
    pub rpc: RpcState,
    /// SYS RPC channel state (external ↔ libqaul SYS channels)
    pub sys: SysRpcState,
    /// Active event subscribers (request_id → subscriber info). Populated
    /// by the long-running Subscribe RPC; events are pushed via
    /// `crate::rpc::subscribe::Subscribe::fire`.
    pub subscriptions: rpc::subscribe::SubscriptionState,
    /// Connection states (Internet reconnections, BLE)
    pub connections: connections::ConnectionsState,
    /// Node identity (PeerId, Keypair, topic)
    /// Wrapped in RwLock because QaulState is created before Node::init()
    /// loads the real identity from config.
    pub node: std::sync::RwLock<Arc<node::NodeIdentity>>,
    /// Configuration state
    pub config: storage::configuration::ConfigurationState,
    /// Database state
    pub database: storage::database::DatabaseState,
    /// Storage path (set during Storage::init)
    pub storage_path: std::sync::RwLock<String>,
    /// File logger state
    pub filelogger: FileLoggerState,
    /// Default configuration values passed at startup.
    pub default_configs: BTreeMap<String, String>,
    /// Whether the instance has finished initializing (event loop started).
    pub initialized: AtomicBool,
    /// Node metrics (counters and histograms, reset on restart)
    pub metrics: metrics::MetricsState,
}

/// Per-request RPC context threaded through the generated `dispatch::<S, T>`.
///
/// The generated service dispatcher forwards exactly one value (`&S`) to every
/// handler. `RequestContext` borrows the node-wide [`QaulState`] and bundles it
/// with the per-request fields that `QaulState` — shared and instance-scoped —
/// structurally can't hold safely.
///
/// Binding `S = RequestContext` lets handlers reach both the node state and the
/// caller's per-request identity through that one channel.
pub struct RequestContext<'a> {
    /// The node-wide state. Borrowed, not duplicated.
    pub state: &'a QaulState,
    /// Caller identity from the outer `QaulRpc` envelope.
    pub user_id: Vec<u8>,
    /// Correlation id from the outer `QaulRpc` envelope.
    pub request_id: String,
}

impl QaulState {
    /// Replace the router state with the real one after initialization.
    pub fn replace_router(&self, router_state: Arc<router::RouterState>) {
        *self.router.write().unwrap() = router_state;
    }

    /// Replace the node identity with the real one after initialization.
    pub fn replace_node(&self, node_identity: Arc<node::NodeIdentity>) {
        *self.node.write().unwrap() = node_identity;
    }

    /// Replace the user accounts with the ones loaded from configuration.
    pub fn replace_user_accounts(&self, accounts: node::user_accounts::UserAccounts) {
        *self.user_accounts.inner.write().unwrap() = accounts;
    }

    /// Get a snapshot of the current router state.
    pub fn get_router(&self) -> Arc<router::RouterState> {
        self.router.read().unwrap().clone()
    }

    pub fn get_router_v2(&self) -> Option<Arc<RouterV2State>> {
        self.router_v2.read().unwrap().clone()
    }

    /// Get a snapshot of the current node identity.
    pub fn get_node(&self) -> Arc<node::NodeIdentity> {
        self.node.read().unwrap().clone()
    }

    /// Create a `QaulState` suitable for simulation / testing.
    /// Uses temporary in-memory databases and default configuration.
    pub fn new_for_simulation() -> Self {
        let config = storage::configuration::Configuration::default();
        Self {
            router: std::sync::RwLock::new(Arc::new(router::RouterState::new(
                config.routing.clone(),
            ))),
            router_v2: std::sync::RwLock::new(None),
            services: services::ServicesState::new(),
            user_accounts: node::user_accounts::UserAccountsState::new(),
            auth: AuthenticationState::new(),
            rpc: RpcState::new(),
            sys: SysRpcState::new(),
            subscriptions: rpc::subscribe::SubscriptionState::new(),
            connections: connections::ConnectionsState::new(),
            node: std::sync::RwLock::new(Arc::new(node::NodeIdentity::generate())),
            config: storage::configuration::ConfigurationState::from_config(config),
            database: storage::database::DatabaseState::new_temporary(),
            storage_path: std::sync::RwLock::new(String::new()),
            filelogger: FileLoggerState::new(),
            default_configs: BTreeMap::new(),
            initialized: AtomicBool::new(false),
            metrics: metrics::MetricsState::new(),
        }
    }

    /// Create a `QaulState` with defaults suitable for production.
    ///
    /// Configuration and database fields start with defaults and are
    /// populated later by `Storage::init()`.
    pub fn new_production(
        node_identity: Arc<node::NodeIdentity>,
        user_accounts: node::user_accounts::UserAccountsState,
        router_state: Arc<router::RouterState>,
        default_configs: BTreeMap<String, String>,
    ) -> Self {
        Self {
            router: std::sync::RwLock::new(router_state),
            router_v2: std::sync::RwLock::new(None),
            services: services::ServicesState::new(),
            user_accounts,
            auth: AuthenticationState::new(),
            rpc: RpcState::new(),
            sys: SysRpcState::new(),
            subscriptions: rpc::subscribe::SubscriptionState::new(),
            connections: connections::ConnectionsState::new(),
            node: std::sync::RwLock::new(node_identity),
            config: storage::configuration::ConfigurationState::new(),
            database: storage::database::DatabaseState::new_temporary(),
            storage_path: std::sync::RwLock::new(String::new()),
            filelogger: FileLoggerState::new(),
            default_configs,
            initialized: AtomicBool::new(false),
            metrics: metrics::MetricsState::new(),
        }
    }
}

/// Libqaul - Main library instance
///
/// # Usage
///
/// ```rust,ignore
/// // Create a new instance
/// let libqaul = Libqaul::new(storage_path, None).await;
///
/// // Run the event loop
/// libqaul.run().await;
/// ```
pub struct Libqaul {
    /// Unified instance-based state (owns all sub-states).
    /// Event-loop handlers and RPC dispatch use this instead of globals.
    pub state: Arc<QaulState>,

    /// Storage module (configuration and database)
    pub storage: Arc<StorageModule>,

    /// Node module (identity and user accounts)
    pub node: Arc<NodeModule>,

    /// Router module (routing configuration)
    pub router: Arc<RouterModule>,

    /// Services module (messaging, feed, chat, etc.)
    pub services: Arc<std::sync::RwLock<ServicesModule>>,

    /// Connections module (network connections state)
    pub connections: Arc<std::sync::RwLock<ConnectionsModule>>,

    /// RPC module state
    pub rpc: Arc<std::sync::RwLock<RpcModule>>,

    /// RPC channel receiver (from external to libqaul)
    rpc_receiver: Receiver<Vec<u8>>,

    /// Outbound frames from router_v2,
    router_v2_rx: Mutex<Option<UnboundedReceiver<OutboundMsg>>>,

    /// SYS channel receiver (from external to libqaul)
    sys_receiver: Receiver<Vec<u8>>,

    /// Whether this instance has finished initializing
    initialized: AtomicBool,
}

impl Libqaul {
    /// Create a new Libqaul instance
    ///
    /// This initializes all modules (storage, node, router, connections, services)
    /// and returns an instance ready to run.
    ///
    /// # Arguments
    ///
    /// * `storage_path` - Path where libqaul can save all data
    /// * `def_config` - Optional configuration values (e.g., listening port)
    ///
    /// # Returns
    ///
    /// A new `Libqaul` instance wrapped in `Arc` for shared ownership
    pub async fn new(
        storage_path: String,
        def_config: Option<BTreeMap<String, String>>,
    ) -> Arc<Self> {
        // print storage path
        println!("storage path: {}", storage_path);

        // check if we need to upgrade our stored data
        if upgrade::Upgrade::init(storage_path.clone()) == false {
            println!("upgrade to new version failed");
            std::process::exit(1);
        }

        // check configuration options
        let def_configs = def_config.unwrap_or_default();

        // Default configs are stored in QaulState and applied after Configuration::init().

        // Bootstrap QaulState early with defaults so that Storage::init(),
        // Configuration::init(), and DataBase::init() can write into it.
        let qaul_state = {
            // Create a temporary NodeIdentity; will be replaced after config is loaded.
            let temp_node = Arc::new(node::NodeIdentity::generate());
            let temp_router = Arc::new(router::RouterState::new(
                storage::configuration::RoutingOptions::default(),
            ));
            Arc::new(QaulState::new_production(
                temp_node,
                node::user_accounts::UserAccountsState::new(),
                temp_router,
                def_configs,
            ))
        };
        // Initialize storage module.
        // Storage::init() now writes storage_path, config, and database
        // into QaulState.
        let storage = Arc::new(StorageModule::new(&qaul_state, storage_path.clone()));

        // Apply default port override from CLI-provided config, if any.
        if let Some(port_str) = qaul_state.default_configs.get("port") {
            if let Ok(port) = port_str.parse::<u16>() {
                let mut config = qaul_state.config.inner.write().unwrap();
                config.internet.listen = {
                    let listen_ipv4_quic = format!("/ip4/0.0.0.0/udp/{}/quic-v1", port);
                    let listen_ipv4 = format!("/ip4/0.0.0.0/tcp/{}", port);
                    let listen_ipv6_quic = format!("/ip6/::/udp/{}/quic-v1", port);
                    let listen_ipv6 = format!("/ip6/::/tcp/{}", port);
                    vec![listen_ipv4_quic, listen_ipv4, listen_ipv6_quic, listen_ipv6]
                };
                // Asking for a port and then not listening on it is never what
                // was meant. `do_listen` defaults to false, so without this the
                // addresses were rewritten and nothing ever bound them.
                config.internet.do_listen = true;
            }
        }

        // Initialize logger (pass shared config handle so FileLogger can read
        // the enable/disable flag that FileLoggerState will toggle at runtime).
        Self::init_logger(&storage_path, qaul_state.filelogger.config_handle());

        log::trace!("test log to ensure that logging is working");

        // initialize node module (instance-based)
        let node = {
            let config = storage.config.read().unwrap();
            Arc::new(NodeModule::new(&config))
        };

        qaul_state.replace_node(node.node.clone());

        {
            let config = storage.config.read().unwrap();
            qaul_state.replace_user_accounts(UserAccounts::create_from_config(&config));
        }

        // initialize router module (instance-based)
        let router = {
            let config = storage.config.read().unwrap();
            Arc::new(RouterModule::new(&config))
        };

        // Also initialize global router state for backward compatibility
        Router::init(&*qaul_state);

        let mut config_v2 = storage::configuration::Configuration::get(&qaul_state)
            .v2_routing
            .clone();

        if !config_v2.enabled {
            if let Some(flag) = qaul_state.default_configs.get("routing_v2") {
                if matches!(flag.as_str(), "1" | "true" | "yes") {
                    config_v2.enabled = true;
                    log::info!("routing v2 forced on for this run (--routing-v2 / QAUL_ROUTING_V2); config.yaml left unchanged");
                }
            }
        }

        let mut router_v2_rx = None;
        if config_v2.enabled {
            let router_v2_handle = {
                let host_kp = crate::node::Node::get_keys(&qaul_state);
                let storage_path = storage::Storage::get_path(&qaul_state);
                init_router_v2(host_kp, &storage_path, config_v2)
            };
            *qaul_state.router_v2.write().unwrap() = Some(Arc::clone(&router_v2_handle.state));

            router_v2_rx = Some(router_v2_handle.rx);
        }

        // metrics: an explicit config choice wins, otherwise the
        // client's startup default decides (off when not given)
        {
            let config = storage::configuration::Configuration::get(&qaul_state);
            let client_default = qaul_state
                .default_configs
                .get("metrics")
                .is_some_and(|v| v == "true");
            qaul_state
                .metrics
                .set_enabled(config.metrics.enabled.unwrap_or(client_default));
        }

        // Bring back the sessions of accounts that were left logged in
        rpc::authentication::Authentication::restore_sessions(&qaul_state);

        // Now that real node identity and user accounts are loaded, register
        // local users in the router's connection table.
        {
            let rs = qaul_state.get_router();
            let node_id = crate::node::Node::get_id(&qaul_state);
            for user in crate::node::user_accounts::UserAccounts::get_user_info(&qaul_state) {
                rs.connections.add_local_user(user.id, node_id);
            }
        }

        // this binds the hosted user into router_v2's user index space (§3.2, §3.5).
        if let Some(router_v2) = qaul_state.get_router_v2() {
            for account in crate::node::user_accounts::UserAccounts::get_all_users(&qaul_state) {
                let routing_id = account.routing_user_id();
                router_v2.register_hosted_user(routing_id, 0, account.multikey());
                UserAccounts::publish_hosted_profile(&qaul_state, &router_v2, &account);

                // An account created while v2 was disabled never reached the
                // issuance path in `UserAccounts::create`, so it has no entry
                // to restore. Issue one now rather than leaving the user
                // unroutable under node form (§3.2, §10.2).
                if !router_v2.has_self_delegation(&routing_id) {
                    UserAccounts::publish_self_delegation(&qaul_state, &router_v2, &account);
                }
            }
        }

        // Initialize node global state for backward compatibility.
        // This now delegates to qaul_state.node and saves config if needed.
        Node::init(&qaul_state);

        // Use the QaulState's channel receivers
        let rpc_receiver = qaul_state.rpc.libqaul_receive.clone();
        let sys_receiver = qaul_state.sys.libqaul_receive.clone();

        // initialize services module (instance-based)
        let services = Arc::new(std::sync::RwLock::new(ServicesModule::new()));
        {
            let mut svc = services.write().unwrap();
            svc.initialize(&*qaul_state);
        }

        // Also initialize global state for backward compatibility
        // Note: Services::init() is now redundant since ServicesModule::initialize()
        // does the same thing, but we keep it for explicit backward compatibility
        // Services::init();

        // Create connections module (instance-based wrapper)
        let connections = Arc::new(std::sync::RwLock::new(ConnectionsModule::new()));

        // Create RPC module (instance-based wrapper)
        let rpc_module = Arc::new(std::sync::RwLock::new(RpcModule::new()));
        {
            let mut rpc = rpc_module.write().unwrap();
            rpc.set_initialized();
        }

        let instance = Arc::new(Self {
            state: qaul_state,
            storage,
            node,
            router,
            services,
            connections,
            rpc: rpc_module,
            rpc_receiver,
            sys_receiver,
            initialized: AtomicBool::new(false),
            router_v2_rx: Mutex::new(router_v2_rx),
        });

        instance
    }

    /// Initialize the logger with appropriate configuration for the platform
    fn init_logger(
        storage_path: &str,
        log_config: Arc<std::sync::RwLock<utilities::filelogger::FileLoggerConfig>>,
    ) {
        let path = Path::new(storage_path);
        let log_path = path.join("logs");

        // create log directory if missing
        std::fs::create_dir_all(&log_path).unwrap();

        // create log file name
        let log_file_name: String =
            "error_".to_string() + Timestamp::get_timestamp().to_string().as_str() + ".log";
        let log_file_path = log_path.join(log_file_name);

        // maintain log files (keep only last 2)
        let paths = std::fs::read_dir(&log_path).unwrap();

        let mut logfiles: BTreeMap<i64, String> = BTreeMap::new();
        let mut logfile_times: Vec<i64> = vec![];
        for path in paths {
            let filename = String::from(path.as_ref().unwrap().path().to_str().unwrap());
            let metadata = std::fs::metadata(filename.clone()).unwrap();
            let mtime = FileTime::from_last_modification_time(&metadata);
            logfile_times.push(mtime.seconds());
            logfiles.insert(mtime.seconds(), filename);
        }
        logfile_times.sort();

        if logfile_times.len() > 2 {
            for i in 0..(logfile_times.len() - 2) {
                if let Some(filename) = logfiles.get(&logfile_times[i]) {
                    std::fs::remove_file(std::path::Path::new(filename)).unwrap();
                }
            }
        }

        // logging on android with android logger
        #[cfg(target_os = "android")]
        {
            let env_logger = Box::new(android_logger::AndroidLogger::new(
                Config::default().with_max_level(log::LevelFilter::Info),
            ));
            let w_logger = FileLogger::new(
                *simplelog::WriteLogger::new(
                    simplelog::LevelFilter::Error,
                    simplelog::Config::default(),
                    File::create(log_file_path).unwrap(),
                ),
                log_config.clone(),
            );
            multi_log::MultiLogger::init(vec![env_logger, Box::new(w_logger)], log::Level::Info)
                .unwrap();
        }

        // logging on ios
        #[cfg(target_os = "ios")]
        {
            let env_logger = Box::new(
                pretty_env_logger::formatted_builder()
                    .filter(None, log::LevelFilter::Info)
                    .build(),
            );
            let w_logger = FileLogger::new(
                *simplelog::WriteLogger::new(
                    simplelog::LevelFilter::Error,
                    simplelog::Config::default(),
                    File::create(log_file_path).unwrap(),
                ),
                log_config.clone(),
            );
            multi_log::MultiLogger::init(vec![env_logger, Box::new(w_logger)], log::Level::Info)
                .unwrap();
        }

        // only use the simple logger on desktop systems
        #[cfg(not(any(target_os = "android", target_os = "ios")))]
        {
            let env_log_level = match std::env::var("RUST_LOG") {
                Ok(value) if !value.trim().is_empty() => value,
                _ => String::from("info"),
            };

            let env_logger = Box::new(
                pretty_env_logger::formatted_timed_builder()
                    .parse_filters(&env_log_level)
                    .build(),
            );

            let level_filter = log::LevelFilter::Trace;
            let w_logger = FileLogger::new(
                *simplelog::WriteLogger::new(
                    simplelog::LevelFilter::Error,
                    simplelog::Config::default(),
                    File::create(log_file_path).unwrap(),
                ),
                log_config.clone(),
            );
            let _ = multi_log::MultiLogger::init(
                vec![env_logger, Box::new(w_logger)],
                level_filter.to_level().unwrap_or(log::Level::Trace),
            );
        }
    }

    /// Check if this instance has finished initializing
    pub fn is_initialized(&self) -> bool {
        self.initialized.load(Ordering::SeqCst)
    }

    /// Get the storage path for this instance
    pub fn storage_path(&self) -> &str {
        self.storage.get_path()
    }

    /// Get reference to the storage module
    pub fn storage(&self) -> &StorageModule {
        &self.storage
    }

    /// Get reference to the node module
    pub fn node(&self) -> &NodeModule {
        &self.node
    }

    /// Get the node's PeerId
    pub fn node_id(&self) -> libp2p::PeerId {
        self.node.id()
    }

    /// Get reference to the router module
    pub fn router(&self) -> &RouterModule {
        &self.router
    }

    /// Get reference to the services module
    pub fn services(&self) -> &std::sync::RwLock<ServicesModule> {
        &self.services
    }

    /// Get reference to the connections module
    pub fn connections(&self) -> &std::sync::RwLock<ConnectionsModule> {
        &self.connections
    }

    /// Get reference to the RPC module
    pub fn rpc_module(&self) -> &std::sync::RwLock<RpcModule> {
        &self.rpc
    }

    /// Run the main event loop
    ///
    /// This method runs forever, processing events from all modules.
    /// It should be called after `new()` returns.
    pub async fn run(&self) {
        // initialize Connection Modules
        let conn = Connections::init(&*self.state).await;
        let mut internet = conn.internet.unwrap();
        let mut lan = conn.lan.unwrap();

        // build BLE transport wrapper, honouring the persisted
        // config.ble.active flag for its initial status.
        let mut ble_transport = BleTransport::new(&self.state);

        // build transport registry
        let mut registry = connections::TransportRegistry::new();
        registry.register(&lan as &dyn Transport);
        registry.register(&internet as &dyn Transport);
        registry.register(&ble_transport as &dyn Transport);

        // Set up all the tickers for periodic tasks
        let mut rpc_ticker = Ticker::new(Duration::from_millis(10));
        let mut sys_ticker = Ticker::new(Duration::from_millis(10));
        let mut flooding_ticker = Ticker::new(Duration::from_millis(100));
        let mut feedreq_ticker = Ticker::new(Duration::from_millis(100));
        let mut feedresp_ticker = Ticker::new(Duration::from_millis(100));
        let mut userreq_ticker = Ticker::new(Duration::from_millis(100));
        let mut userresp_ticker = Ticker::new(Duration::from_millis(100));
        let mut routing_info_ticker = Ticker::new(Duration::from_millis(100));
        let mut connection_ticker = Ticker::new(Duration::from_millis(1000));
        let mut routing_table_ticker = Ticker::new(Duration::from_millis(1000));
        let mut messaging_ticker = Ticker::new(Duration::from_millis(10));
        let mut retransmit_ticker = Ticker::new(Duration::from_millis(1000));
        let mut router_v2_ticker = Ticker::new(Duration::from_millis(100));
        // per 10.4 refresh. The cadence is 3 h
        let mut delegation_refresh_ticker = Ticker::new(Duration::from_secs(300));
        let mut delegation_setup_ticker = Ticker::new(Duration::from_secs(5));
        // No rotation ticker: session rotation is clock-free. Draining
        // sessions are retired by nonce in the decrypt path (see
        // `after_decrypt_rotation`), not by a periodic wall-clock scan.

        // Mark as initialized (both on Libqaul and QaulState for API compatibility)
        self.initialized.store(true, Ordering::SeqCst);
        self.state.initialized.store(true, Ordering::SeqCst);

        log::trace!("initializing finished, start event loop");

        // Run the event loop
        self.event_loop(
            &mut lan,
            &mut internet,
            &mut ble_transport,
            &mut rpc_ticker,
            &mut sys_ticker,
            &mut flooding_ticker,
            &mut feedreq_ticker,
            &mut feedresp_ticker,
            &mut userreq_ticker,
            &mut userresp_ticker,
            &mut routing_info_ticker,
            &mut connection_ticker,
            &mut routing_table_ticker,
            &mut messaging_ticker,
            &mut retransmit_ticker,
            &mut router_v2_ticker,
            &mut delegation_refresh_ticker,
            &mut delegation_setup_ticker,
        )
        .await;
    }

    /// Internal event loop implementation
    #[allow(clippy::too_many_arguments)]
    async fn event_loop(
        &self,
        lan: &mut connections::lan::Lan,
        internet: &mut connections::internet::Internet,
        ble: &mut BleTransport,
        rpc_ticker: &mut Ticker,
        sys_ticker: &mut Ticker,
        flooding_ticker: &mut Ticker,
        feedreq_ticker: &mut Ticker,
        feedresp_ticker: &mut Ticker,
        userreq_ticker: &mut Ticker,
        userresp_ticker: &mut Ticker,
        routing_info_ticker: &mut Ticker,
        connection_ticker: &mut Ticker,
        routing_table_ticker: &mut Ticker,
        messaging_ticker: &mut Ticker,
        retransmit_ticker: &mut Ticker,
        router_v2_ticker: &mut Ticker,
        delegation_refresh_ticker: &mut Ticker,
        delegation_setup_ticker: &mut Ticker,
    ) {
        // Take a snapshot of the router state once; it doesn't change after init.
        let router = self.state.get_router();
        let mut last_tick = SystemTime::now();
        let mut last_quic = true;
        loop {
            let evt = {
                let lan_active = matches!(lan.status(), TransportStatus::Running);
                let lan_fut = async {
                    if lan_active {
                        lan.swarm.next().await
                    } else {
                        std::future::pending().await
                    }
                }
                .fuse();
                let internet_active = matches!(internet.status(), TransportStatus::Running);
                let internet_fut = async {
                    if internet_active {
                        internet.swarm.next().await
                    } else {
                        std::future::pending().await
                    }
                }
                .fuse();
                let rpc_fut = rpc_ticker.next().fuse();
                let sys_fut = sys_ticker.next().fuse();
                let flooding_fut = flooding_ticker.next().fuse();
                let feedreq_fut = feedreq_ticker.next().fuse();
                let feedresp_fut = feedresp_ticker.next().fuse();
                let userreq_fut = userreq_ticker.next().fuse();
                let userresp_fut = userresp_ticker.next().fuse();
                let routing_info_fut = routing_info_ticker.next().fuse();
                let connection_fut = connection_ticker.next().fuse();
                let routing_table_fut = routing_table_ticker.next().fuse();
                let messaging_fut = messaging_ticker.next().fuse();
                let router_v2_fut = router_v2_ticker.next().fuse();
                let delegation_refresh_fut = delegation_refresh_ticker.next().fuse();
                let delegation_setup_fut = delegation_setup_ticker.next().fuse();
                let retransmit_fut = retransmit_ticker.next().fuse();

                pin_mut!(
                    lan_fut,
                    internet_fut,
                    rpc_fut,
                    sys_fut,
                    flooding_fut,
                    feedreq_fut,
                    feedresp_fut,
                    userreq_fut,
                    userresp_fut,
                    routing_info_fut,
                    connection_fut,
                    routing_table_fut,
                    messaging_fut,
                    router_v2_fut,
                    delegation_refresh_fut,
                    delegation_setup_fut,
                    retransmit_fut,
                );

                select! {
                    lan_event = lan_fut => {
                        match lan_event.unwrap() {
                            libp2p::swarm::SwarmEvent::ConnectionEstablished{peer_id,  ..} => {
                                log::trace!("lan connection established: {:?}", peer_id);
                            }
                            libp2p::swarm::SwarmEvent::ConnectionClosed{peer_id, num_established, ..} => {
                                log::trace!("lan connection closed: {:?}", peer_id);
                                self.state.connections.ping_failures.forget(ConnectionModule::Lan, peer_id);
                                // we're using this to guard against if a peer holds multiple connections
                                // so that it doesn't remove when others are still connected
                                if num_established == 0 {
                                        if let Some(r_v2) = self.state.get_router_v2() {
                                            r_v2.remove_neighbour_transport(peer_id, ConnectionModule::Lan);
                                        } else {
                                            router.neighbours.delete(ConnectionModule::Lan, peer_id);
                                        }
                                    }

                            },
                            libp2p::swarm::SwarmEvent::Behaviour(behaviour) => {
                                if let Some(peer_id) = lan.swarm.behaviour_mut().process_events(&*self.state, behaviour) {
                                    let _ = lan.swarm.disconnect_peer_id(peer_id);
                                }
                            }
                            _ => {}
                        }
                        None
                    },
                    internet_event = internet_fut => {
                        match internet_event.unwrap() {
                            libp2p::swarm::SwarmEvent::OutgoingConnectionError{error, ..} => {
                                match error {
                                    libp2p::swarm::DialError::Transport(unreachable_addrs) => {
                                        for (addr, _) in unreachable_addrs {
                                            if let Some(conf) = Internet::config_address(&*self.state, &addr) {
                                                self.state.connections.internet.add_reconnection(conf);
                                            }
                                        }
                                    },
                                    _ => {
                                        log::trace!("INTERNET Outgoing Connection Error");
                                    }
                                }
                            }
                            libp2p::swarm::SwarmEvent::ConnectionEstablished{peer_id, endpoint, ..} => {
                                match endpoint{
                                    libp2p::core::ConnectedPoint::Dialer{address, ..} =>{
                                        log::info!("connection established! peer={}, endpoint={}", peer_id.to_base58(), address.to_string());
                                        // Key by the config entry (we may dial a QUIC entry as TCP in the background on iOS, then it needs converted to QUIC here).
                                        let address = Internet::config_address(&*self.state, &address).unwrap_or(address);
                                        self.state.connections.internet.remove_reconnection(address.clone());
                                        self.state.connections.internet.add_connection(address.to_string(), &peer_id);
                                    }
                                    _ => {}
                                }
                            }
                            libp2p::swarm::SwarmEvent::ConnectionClosed{peer_id, endpoint, num_established, ..} => {
                                log::trace!("internet connection closed: {:?}", peer_id);
                                self.state.connections.ping_failures.forget(ConnectionModule::Internet, peer_id);
                                if num_established == 0 {
                                        if let Some(r_v2) = self.state.get_router_v2() {
                                            r_v2.remove_neighbour_transport(peer_id, ConnectionModule::Internet);
                                        } else {
                                            router.neighbours.delete(ConnectionModule::Internet, peer_id);
                                        }
                                    }

                                match endpoint {
                                    libp2p::core::ConnectedPoint::Dialer{address, ..} =>{
                                        if let Some(conf) = Internet::config_address(&*self.state, &address) {
                                            self.state.connections.internet.add_reconnection(conf);
                                        }
                                    }
                                    _ => {}
                                }
                            }
                            libp2p::swarm::SwarmEvent::Behaviour(behaviour) => {
                                if let Some(peer_id) = internet.swarm.behaviour_mut().process_events(&*self.state, behaviour) {
                                    let _ = internet.swarm.disconnect_peer_id(peer_id);
                                }
                            }
                            _ => {}
                        }
                        None
                    },
                    _rpc_event = rpc_fut => Some(EventType::Rpc),
                    _sys_event = sys_fut => Some(EventType::Sys),
                    _flooding_event = flooding_fut => Some(EventType::Flooding),
                    _feedreq_event = feedreq_fut => Some(EventType::FeedRequest),
                    _feedresp_event = feedresp_fut => Some(EventType::FeedResponse),
                    _userreq_event = userreq_fut => Some(EventType::UserRequest),
                    _userresp_event = userresp_fut => Some(EventType::UserResponse),
                    _routing_info_event = routing_info_fut => Some(EventType::RoutingInfo),
                    _connection_event = connection_fut => Some(EventType::ReConnecting),
                    _routing_table_event = routing_table_fut => Some(EventType::RoutingTable),
                    _messaging_event = messaging_fut => Some(EventType::Messaging),
                    _router_v2_event = router_v2_fut => Some(EventType::RouterV2Outbound),
                    _delegation_refresh_event = delegation_refresh_fut => Some(EventType::DelegationRefresh),
                    _delegation_setup_event = delegation_setup_fut => Some(EventType::DelegationSetup),
                    _retransmit_event = retransmit_fut => Some(EventType::Retransmit),
                }
            };

            if let Some(event) = evt {
                self.handle_event(event, lan, internet, ble, &mut last_tick, &mut last_quic)
                    .await;
            }
        }
    }

    /// Handle a single event from the event loop.
    async fn handle_event(
        &self,
        event: EventType,
        lan: &mut connections::lan::Lan,
        internet: &mut connections::internet::Internet,
        ble: &mut BleTransport,
        last_tick: &mut SystemTime,
        last_quic: &mut bool,
    ) {
        // Reuse the router snapshot taken in event_loop() instead of cloning the Arc again.
        let router = self.state.get_router();
        match event {
            EventType::Rpc => {
                if let Ok(rpc_message) = self.rpc_receiver.try_recv() {
                    Rpc::process_received_message(
                        &*self.state,
                        rpc_message,
                        Some(lan),
                        Some(internet),
                        Some(ble),
                    )
                    .await;
                }
            }
            EventType::Sys => {
                if let Ok(sys_message) = self.sys_receiver.try_recv() {
                    Sys::process_received_message(
                        &*self.state,
                        sys_message,
                        Some(lan),
                        Some(internet),
                    );
                }
            }
            EventType::Flooding => {
                let mut flooder = router.flooder.inner.write().unwrap();
                while let Some(msg) = flooder.to_send.pop_front() {
                    if !matches!(msg.incoming_via, ConnectionModule::Lan) {
                        lan.publish_floodsub(&*self.state, msg.topic.clone(), msg.message.clone());
                    }
                    if !matches!(msg.incoming_via, ConnectionModule::Internet) {
                        internet.publish_floodsub(
                            &*self.state,
                            msg.topic.clone(),
                            msg.message.clone(),
                        );
                    }
                    // Always forward over BLE, even when it came in over BLE: unlike LAN/Internet flood,
                    // skipping it stopped posts after one hop. The feed stores seen check prior to flooding prevents duplicates/looping.
                    Ble::send_feed_message(&*self.state, msg.topic, msg.message);
                }
            }
            EventType::FeedRequest => {
                let mut feed_requester = router.feed_requester.inner.write().unwrap();
                while let Some(request) = feed_requester.to_send.pop_front() {
                    let connection_module = router.neighbours.is_neighbour(&request.neighbour_id);
                    if connection_module == ConnectionModule::None {
                        log::error!(
                            "sending feed requests, node is not a neighbour anymore: {:?}",
                            request.neighbour_id
                        );
                        continue;
                    }
                    let data = RouterInfo::create_feed_request(&*self.state, &request.feed_ids);
                    Self::send_via_module(
                        &*self.state,
                        connection_module,
                        request.neighbour_id,
                        data,
                        lan,
                        internet,
                        ble,
                    );
                }
            }
            EventType::FeedResponse => {
                let mut feed_responser = router.feed_responser.inner.write().unwrap();
                while let Some(request) = feed_responser.to_send.pop_front() {
                    let connection_module = router.neighbours.is_neighbour(&request.neighbour_id);
                    if connection_module == ConnectionModule::None {
                        log::error!(
                            "sending feed requests, node is not a neighbour anymore: {:?}",
                            request.neighbour_id
                        );
                        continue;
                    }
                    let data = RouterInfo::create_feed_response(&*self.state, &request.feeds);
                    Self::send_via_module(
                        &*self.state,
                        connection_module,
                        request.neighbour_id,
                        data,
                        lan,
                        internet,
                        ble,
                    );
                }
            }
            EventType::UserRequest => {
                let mut user_requester = router.user_requester.inner.write().unwrap();
                while let Some(request) = user_requester.to_send.pop_front() {
                    let connection_module = router.neighbours.is_neighbour(&request.neighbour_id);
                    if connection_module == ConnectionModule::None {
                        log::error!(
                            "sending feed requests, node is not a neighbour anymore: {:?}",
                            request.neighbour_id
                        );
                        continue;
                    }
                    let data = RouterInfo::create_user_request(&*self.state, &request.user_ids);
                    Self::send_via_module(
                        &*self.state,
                        connection_module,
                        request.neighbour_id,
                        data,
                        lan,
                        internet,
                        ble,
                    );
                }
            }
            EventType::UserResponse => {
                let mut user_responser = router.user_responser.inner.write().unwrap();
                while let Some(request) = user_responser.to_send.pop_front() {
                    let connection_module = router.neighbours.is_neighbour(&request.neighbour_id);
                    if connection_module == ConnectionModule::None {
                        log::error!(
                            "sending feed requests, node is not a neighbour anymore: {:?}",
                            request.neighbour_id
                        );
                        continue;
                    }
                    let data = RouterInfo::create_user_response(&*self.state, &request.users);
                    Self::send_via_module(
                        &*self.state,
                        connection_module,
                        request.neighbour_id,
                        data,
                        lan,
                        internet,
                        ble,
                    );
                }
            }
            EventType::RoutingInfo => {
                // v1 route emission. `qaul_info_event` already branches the
                // receive side to v2; guarding the send side completes the
                // pair.
                if self.state.get_router_v2().is_some() {
                    return;
                }
                if let Some((neighbour_id, connection_module, data)) =
                    RouterInfo::check_scheduler(&*self.state, &router)
                {
                    log::trace!(
                        "sending routing information via {:?} to {:?}, {:?}",
                        connection_module,
                        neighbour_id,
                        Timestamp::get_timestamp()
                    );
                    Self::send_via_module(
                        &*self.state,
                        connection_module,
                        neighbour_id,
                        data,
                        lan,
                        internet,
                        ble,
                    );
                }
            }
            EventType::ReConnecting => {
                let gap = SystemTime::now().duration_since(*last_tick).unwrap_or(Duration::ZERO);
                let quic_state_wanted = self.state.connections.quic_enabled.load(SeqCst);
                // iOS only for now: only iOS can chnage the quic state and we only check for the gap on iOS.
                // However, this bug may exist on android/linux, this needs investigated but for now we keep it locked to iOS.
                if (cfg!(target_os = "ios") && gap > Duration::from_secs(3)) || quic_state_wanted != *last_quic {
                    // Rebuild the swarms when:
                    // 1. the tick gap shows the app was frozen (ios has left the suspended state, TCP sockets may have been reclaimed)
                    // 2. the quic flag flipped (iOS entered the foreground or background, QUIC has problems in background)

                    // Quinns UDP driver can't be stopped on its own, so we need to drop it before it suspends,
                    // and return it only when we enter the foreground again. While in the background, TCP is used instead.
                    // If this isn't enforced, Quinn can cause a fatal crash on iOS when it returns from suspension,
                    // due to the UDP driver maxing out CPU trying to read from the sockets it has lost. 
                    let node_keys: libp2p::identity::Keypair = Node::get_keys(&self.state);

                    internet.temp_stop();
                    lan.temp_stop();

                    *internet = Internet::init(&self.state, &node_keys).await;
                    *lan = Lan::init(&self.state, &node_keys).await;
                    log::info!("rebuilding LAN/Internet swarms: gap {:?}, quic {} -> {}", gap, *last_quic, quic_state_wanted);
                    *last_quic = quic_state_wanted;
                }
                *last_tick = SystemTime::now();
                if let Some(addr) = self.state.connections.internet.check_reconnection() {
                    log::trace!("redial....: {:?}", addr);
                    Internet::peer_redial(&addr, internet.quic, &mut internet.swarm).await;
                    self.state.connections.internet.set_redialed(&addr);
                }

                // Redial remembered LAN neighbours that are not connected,
                // including ones mDNS has since forgotten.
                if matches!(lan.status(), TransportStatus::Running) {
                    let now = Timestamp::get_timestamp();
                    for peer in lan.swarm.behaviour_mut().redial_pass(now) {
                        log::debug!("lan redial: {peer:?} is remembered but not connected");
                        let _ = lan.swarm.dial(peer);
                    }
                }
            }
            EventType::RoutingTable => {
                // when v2 is active, it does not write to v1's connection table, so the RPC
                // surface reads an empty map unless we rebuild it from v2
                let table = match self.state.get_router_v2() {
                    Some(v2) => v2.create_v1_routing_table(Timestamp::get_timestamp()),
                    None => router
                        .connections
                        .create_routing_table(&router.configuration),
                };
                router.routing_table.set(table);
            }
            EventType::Messaging => {
                if let Some((neighbour_id, connection_module, data)) = self
                    .state
                    .services
                    .messaging
                    .check_scheduler(&router.routing_table, self.state.get_router_v2().as_ref())
                {
                    log::trace!(
                        "sending messaging message via {:?} to {}",
                        connection_module,
                        neighbour_id.to_base58()
                    );
                    match connection_module {
                        ConnectionModule::Lan => {
                            lan.send_qaul_messaging_message(&*self.state, neighbour_id, data);
                        }
                        ConnectionModule::Internet => {
                            internet.send_qaul_messaging_message(&*self.state, neighbour_id, data);
                        }
                        ConnectionModule::Ble1m | ConnectionModule::BleCoded => {
                            Ble::send_messaging_message(&*self.state, neighbour_id, data);
                        }
                        ConnectionModule::Local => {
                            let message = qaul_messaging::types::QaulMessagingReceived {
                                received_from: neighbour_id,
                                data,
                            };
                            Messaging::received(&*self.state, message, ConnectionModule::Local);
                        }
                        ConnectionModule::None => {}
                    }
                }
            }
            EventType::Retransmit => {
                // MessagingRetransmit::process() uses Messaging::state() for
                // unconfirmed messages, RoutingTable::get_online_users, and
                // Messaging::schedule_message — all routed through QaulState.
                services::messaging::retransmit::MessagingRetransmit::process(&*self.state);
            }
            EventType::RouterV2Outbound => {
                const MAX_PER_TICK: usize = 64;
                let router_v2 = self.state.get_router_v2();
                let mut guard = self.router_v2_rx.lock().unwrap();
                if let Some(rx) = guard.as_mut() {
                    for _ in 0..MAX_PER_TICK {
                        let Ok(msg) = rx.try_recv() else { break };
                        match msg.transport {
                            ConnectionModule::Local | ConnectionModule::None => {
                                log::debug!(
                                    "router_v2: dropping frame for unsendable transport {:?}",
                                    msg.transport
                                );
                            }
                            transport => {
                                // a disabled transport drops what it is
                                // handed, so it is not counted as sent
                                let enabled = match transport {
                                    ConnectionModule::Lan => lan.is_enabled(),
                                    ConnectionModule::Internet => internet.is_enabled(),
                                    _ => ble.is_enabled(),
                                };
                                if let (true, Some(r)) = (enabled, router_v2.as_ref()) {
                                    r.count_outbound(&msg);
                                }
                                log::debug!(
                                    target: "libqaul::router_v2",
                                    "router_v2 SEND → peer={} transport={:?} type={:#04x} bytes={}",
                                    msg.peer,
                                    transport,
                                    msg.bytes.get(1).copied().unwrap_or(0),
                                    msg.bytes.len(),
                                );
                                match msg.kind {
                                    router_v2::OutboundKind::Routing => Self::send_via_module(
                                        &*self.state,
                                        transport,
                                        msg.peer,
                                        msg.bytes,
                                        lan,
                                        internet,
                                        ble,
                                    ),
                                    // §11.2 puts management on a behaviour
                                    // of its own, so it cannot ride the
                                    // routing pipe.
                                    router_v2::OutboundKind::Management => match transport {
                                        ConnectionModule::Lan => lan.send_qaul_management_message(
                                            &*self.state,
                                            msg.peer,
                                            msg.bytes,
                                        ),
                                        ConnectionModule::Internet => internet
                                            .send_qaul_management_message(
                                                &*self.state,
                                                msg.peer,
                                                msg.bytes,
                                            ),
                                        ConnectionModule::Ble1m | ConnectionModule::BleCoded => ble
                                            .send_qaul_management_message(
                                                &*self.state,
                                                msg.peer,
                                                msg.bytes,
                                            ),
                                        ConnectionModule::Local | ConnectionModule::None => {}
                                    },
                                }
                            }
                        }
                    }
                }
            }
            EventType::DelegationRefresh => {
                self.refresh_self_delegations();
                self.ensure_cross_host_delegations();
            }
            EventType::DelegationSetup => {
                self.ensure_cross_host_delegations();
            }
        }
    }

    fn refresh_self_delegations(&self) {
        let Some(router_v2) = self.state.get_router_v2() else {
            return;
        };

        let now = Timestamp::get_timestamp();
        let due = router_v2.delegations_due_for_refresh(now);
        if due.is_empty() {
            return;
        }

        for account in UserAccounts::get_all_users(&*self.state) {
            let routing_id = account.routing_user_id();
            if !due.iter().any(|(id, _)| *id == routing_id) {
                continue;
            }

            if UserAccounts::publish_self_delegation(&self.state, &router_v2, &account) {
                log::info!("router_v2: self-delegation for {routing_id:?} refreshed (§10.4)");
            }
        }
    }

    /// §10.3: keep every hosted user carried by some gateway
    fn ensure_cross_host_delegations(&self) {
        let Some(router_v2) = self.state.get_router_v2() else {
            return;
        };

        // A gateway carries its own users (§10.2)
        if router_v2.host_is_gateway() {
            return;
        }

        let now = Timestamp::get_timestamp();
        let ttl_ms = storage::configuration::Configuration::get(&*self.state)
            .v2_routing
            .delegation_ttl
            .saturating_mul(1000);

        self.revoke_broken_delegations();

        for account in UserAccounts::get_all_users(&*self.state) {
            let user_id = account.routing_user_id();
            let Some(target) = router_v2.select_delegation_target(&user_id, now) else {
                continue;
            };
            let Some(target_mk) = target.multikey.as_ref() else {
                continue;
            };

            // §10.1's construction with the *target* as host_node_id — the
            // same signing input as a self-delegation, naming a different
            // node.
            let delegation = account.issue_self_delegation(target_mk, now.saturating_add(ttl_ms));

            router_v2.send_delegation_subscribe(
                router_v2::delegation::DelegationRequest {
                    user_id,
                    target_node_id: target.node_id,
                    delegation,
                },
                now,
            );
        }
    }

    /// §10.5 explicit revocation: tell a gateway to stop carrying a user
    fn revoke_broken_delegations(&self) {
        let Some(router_v2) = self.state.get_router_v2() else {
            return;
        };
        let broken = router_v2.drain_pending_revocations();
        if broken.is_empty() {
            return;
        }

        let accounts = UserAccounts::get_all_users(&*self.state);
        for revocation in broken {
            let Some(account) = accounts
                .iter()
                .find(|a| a.routing_user_id() == revocation.user_id)
            else {
                continue;
            };
            let Some(target_mk) = router_v2.node_public_key(&revocation.target_node_id) else {
                log::debug!(
                    "router_v2: no key for {:?}, leaving the delegation to lapse (§10.5)",
                    revocation.target_node_id
                );
                continue;
            };

            router_v2.send_delegation_revoke(router_v2::delegation::DelegationRequest {
                user_id: revocation.user_id,
                target_node_id: revocation.target_node_id,
                delegation: account.issue_self_delegation(&target_mk, revocation.timeout),
            });
        }
    }

    /// Helper to send data via the appropriate connection module
    fn send_via_module(
        state: &crate::QaulState,
        connection_module: ConnectionModule,
        neighbour_id: libp2p::PeerId,
        data: Vec<u8>,
        lan: &mut connections::lan::Lan,
        internet: &mut connections::internet::Internet,
        ble: &mut BleTransport,
    ) {
        match connection_module {
            ConnectionModule::Lan => lan.send_qaul_info_message(state, neighbour_id, data),
            ConnectionModule::Internet => {
                internet.send_qaul_info_message(state, neighbour_id, data)
            }
            ConnectionModule::Ble1m | ConnectionModule::BleCoded => {
                ble.send_qaul_info_message(state, neighbour_id, data)
            }
            ConnectionModule::Local => {}
            ConnectionModule::None => {}
        }
    }
}

/// Create a new Libqaul instance
///
/// This is the new API that returns an `Arc<Libqaul>` for shared ownership.
/// Use this for integration tests or when you need multiple instances.
///
/// # Example
///
/// ```rust,ignore
/// let instance = libqaul::start_instance(storage_path, None).await;
/// instance.run().await;
/// ```
pub async fn start_instance(
    storage_path: String,
    def_config: Option<BTreeMap<String, String>>,
) -> Arc<Libqaul> {
    Libqaul::new(storage_path, def_config).await
}

/// To see logs on android we need the android logger
#[cfg(target_os = "android")]
extern crate log;

#[cfg(target_os = "android")]
extern crate android_logger;
#[cfg(target_os = "android")]
use android_logger::Config;

/// Event Types of the async loop
enum EventType {
    Rpc,
    Sys,
    Flooding,
    FeedRequest,
    FeedResponse,
    UserRequest,
    UserResponse,
    RoutingInfo,
    ReConnecting,
    RoutingTable,
    Messaging,
    Retransmit,
    RouterV2Outbound,
    DelegationRefresh,
    DelegationSetup,
}

/// Legacy entry point — removed in favor of `Libqaul::new()` + `Libqaul::run()`.
/// Use `start_instance()` or `api::start_instance_in_thread()` instead.
#[deprecated(since = "2.0.0", note = "Use start_instance() instead")]
pub async fn start(storage_path: String, def_config: Option<BTreeMap<String, String>>) -> () {
    let instance = start_instance(storage_path, def_config).await;
    instance.run().await;
}
