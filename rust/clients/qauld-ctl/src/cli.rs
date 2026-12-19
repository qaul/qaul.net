// Copyright (c) 2021 Open Community Project Association https://ocpa.ch
// This software is published under the AGPLv3 license.
//! CLI template for qauld-ctl

use clap::{Args, Parser, Subcommand, ValueEnum};

/// qauld-ctl CLI: Control a running qauld daemon instance
#[derive(Debug, Parser)]
#[command(author, version, about, long_about = None)]
pub struct Cli {
    /// Explicit path to qauld sock. e.g /path/to/qauld.sock
    #[arg(short, long, env = "QAULD_SOCKET")]
    pub socket: Option<String>,
    /// Specify a directory to look for qauld.sock in
    #[arg(short, long)]
    pub dir: Option<String>,

    /// Specify if the output should be in JSON
    #[arg(short, long, default_value = "false")]
    pub json: bool,

    /// Print informational diagnostics (connection banner, etc.) to stderr.
    /// Default is silent for script-friendliness.
    #[arg(short, long, default_value = "false")]
    pub verbose: bool,

    /// How long to wait (seconds) for a response before giving up.
    /// Applies to both the preflight request and the actual command.
    #[arg(short, long, default_value = "10")]
    pub timeout: u64,

    #[command(subcommand)]
    pub command: Commands,
}

#[derive(Subcommand, Debug)]
pub enum Commands {
    /// node details
    Node(NodeArgs),
    /// User Accounts
    Account(AccountArgs),
    /// Functions for all users known by your node
    Users(UsersArgs),
    /// Feed
    Feed(FeedArgs),
    /// Group
    Group(GroupArgs),
    /// Chat
    Chat(ChatArgs),
    /// chat files
    File(ChatFileArgs),
    /// Router information
    Router(RouterArgs),
    /// Noise session rotation: read/write CryptoRotation config, trigger
    /// rotation with a specific peer, inspect the rotation event log.
    Crypto(CryptoArgs),
    /// Debug commands (libqaul-side diagnostics).
    ///
    /// These are intentionally low-overhead RPC round-trips used to
    /// validate the daemon is reachable and behaving. Ported from the
    /// legacy `qaul-cli` `debug` subcommands.
    Debug(DebugArgs),
    /// Node metrics: counters, histograms and per-peer breakdowns.
    ///
    /// `dtn`, `transit` and `storage` require an authenticated session
    /// (see `auth`).
    Metrics(MetricsArgs),
    /// Manage statically-configured internet peer nodes
    ///
    /// Ported from the legacy `qaul-cli` `connections` subcommands.
    Connections(ConnectionsArgs),
    /// Delay-Tolerant Networking storage controls and V2 custody routing
    ///
    /// Ported from the legacy `qaul-cli` `dtn` subcommands; `custody` and
    /// `send-routed` drive V2 source-routed DTN.
    Dtn(DtnArgs),
    /// Manage network transports (LAN, Internet, BLE)
    ///
    /// Toggles are persisted to `config.yaml` by libqaul and survive
    /// restart. Ported from the `qaul-cli` `transports` subcommands.
    Transports(TransportsArgs),
    /// Bluetooth Low Energy module: status, start/stop, discovered peers.
    ///
    /// Direct controls for the BLE transport (separate from the
    /// `transports` toggles, which only enable/disable the wrapper).
    Ble(BleArgs),
    /// WebRTC voice/video calls and signalling (requires the `rtc`
    /// feature; libqaul must be built with `--features rtc`).
    #[cfg(feature = "rtc")]
    Rtc(RtcArgs),
    /// Authentication / session management (legacy username+password flow).
    ///
    /// Ported from the legacy `qaul-cli` `auth` subcommands.
    Auth(AuthArgs),
    /// Start an interactive shell session
    ///
    /// Reads commands from stdin in a REPL loop and dispatches them through
    /// the same RPC client used by single-shot mode. Useful for poking at a
    /// running qauld daemon without re-launching qauld-ctl per command.
    Shell(ShellArgs),
    /// Subscribe to live events from qauld
    ///
    /// Opens a long-running RPC and prints each event (chat messages,
    /// peers connecting/disconnecting, etc.) as it arrives. Run in a
    /// dedicated terminal alongside the shell. Stop with Ctrl-C.
    Subscribe(SubscribeArgs),
    /// Print a shell-completion script to stdout
    ///
    /// Pipe to the right file for your shell, e.g.
    /// `qauld-ctl completions bash > ~/.local/share/bash-completion/completions/qauld-ctl`.
    Completions {
        /// shell to generate completions for
        #[arg(value_enum)]
        shell: ShellKind,
    },
    /// Supervise a qauld daemon: spawn it if not already running,
    /// stream its output, and shut it down on Ctrl-C.
    ///
    /// Useful for dev iteration — `qauld-ctl run` in one window,
    /// any number of `qauld-ctl <cmd>` invocations in another.
    Run(RunArgs),
    /// Launch the terminal UI (ratatui-based).
    ///
    /// Connects to the daemon using the same --socket / --dir / --timeout
    /// flags as the single-shot commands. Requires the binary to have been
    /// built with the `tui` cargo feature (on by default).
    #[cfg(feature = "tui")]
    Tui(TuiArgs),
}

#[derive(Args, Debug)]
pub struct ShellArgs {}

#[cfg(feature = "tui")]
#[derive(Args, Debug)]
pub struct TuiArgs {
    /// Auto-refresh interval (seconds) for the TUI's polled views.
    #[arg(long, default_value = "3")]
    pub refresh: u64,
}

#[derive(Args, Debug)]
pub struct RunArgs {
    /// Path to the qauld binary. Defaults to looking up `qauld` on PATH.
    #[arg(long)]
    pub qauld_path: Option<String>,
}

/// Supported shells for `completions`. Wraps `clap_complete::Shell`
/// so we can derive `ValueEnum` for clap.
#[derive(Copy, Clone, Debug, ValueEnum)]
pub enum ShellKind {
    Bash,
    Zsh,
    Fish,
    PowerShell,
    Elvish,
}

impl From<ShellKind> for clap_complete::Shell {
    fn from(s: ShellKind) -> Self {
        match s {
            ShellKind::Bash => clap_complete::Shell::Bash,
            ShellKind::Zsh => clap_complete::Shell::Zsh,
            ShellKind::Fish => clap_complete::Shell::Fish,
            ShellKind::PowerShell => clap_complete::Shell::PowerShell,
            ShellKind::Elvish => clap_complete::Shell::Elvish,
        }
    }
}

#[derive(Args, Debug)]
pub struct DebugArgs {
    #[command(subcommand)]
    pub command: DebugSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum DebugSubcmd {
    /// request the storage path from libqaul
    Path,
    /// send a heartbeat request; libqaul replies with a Heartbeat response
    Heartbeat,
    /// crash libqaul on purpose (for testing crash logging). Fire-and-forget.
    Panic,
    /// log subcommands (toggle libqaul's file logging)
    Log(LogArgs),
    // NOTE: `rpc sent` and `rpc queued` from qaul-cli read libqaul-side
    // counters in-process. They need a new Debug RPC message to work over
    // qauld's socket — deferred to a follow-up PR.
}

#[derive(Args, Debug)]
pub struct MetricsArgs {
    #[command(subcommand)]
    pub command: MetricsSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum MetricsSubcmd {
    /// print the node-wide metrics snapshot
    Snapshot {
        /// output format; the global `--json` flag takes precedence
        #[arg(long, value_enum, default_value = "table")]
        format: MetricsFormat,
    },
    /// enable metrics collection (persisted)
    Enable,
    /// disable metrics collection (persisted)
    Disable,
    /// DTN messages stored on this node, by sender and receiver
    Dtn,
    /// messages forwarded by this node, by sender and receiver
    Transit,
    /// disk used by the current user's database
    Storage,
}

#[derive(Copy, Clone, Debug, ValueEnum)]
pub enum MetricsFormat {
    /// human readable table
    Table,
    /// Prometheus text exposition format, e.g. for a node_exporter
    /// textfile collector
    Prometheus,
}

#[derive(Args, Debug)]
pub struct LogArgs {
    #[command(subcommand)]
    pub command: LogSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum LogSubcmd {
    /// enable libqaul logging to file. Fire-and-forget.
    Enable,
    /// disable libqaul logging to file. Fire-and-forget.
    Disable,
}

#[derive(Args, Debug)]
pub struct ConnectionsArgs {
    #[command(subcommand)]
    pub command: ConnectionsSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum ConnectionsSubcmd {
    /// node operations on the internet peer list
    Nodes(NodesArgs),
}

#[derive(Args, Debug)]
pub struct NodesArgs {
    #[command(subcommand)]
    pub command: NodesSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum NodesSubcmd {
    /// list all statically configured internet peer nodes
    List,
    /// add a new internet peer node
    Add {
        /// libp2p multiaddress (e.g. `/ip4/144.91.74.192/udp/9229/quic-v1`)
        #[arg(short, long)]
        address: String,
        /// human-readable name to attach to the node
        #[arg(short, long)]
        name: String,
    },
    /// remove an internet peer node
    Remove {
        /// libp2p multiaddress to remove
        #[arg(short, long)]
        address: String,
    },
    /// rename an internet peer node
    Rename {
        /// libp2p multiaddress of the node to rename
        #[arg(short, long)]
        address: String,
        /// new name to attach
        #[arg(short, long)]
        name: String,
    },
    /// activate an internet peer node (enable outbound dialing)
    Activate {
        #[arg(short, long)]
        address: String,
    },
    /// deactivate an internet peer node
    Deactivate {
        #[arg(short, long)]
        address: String,
    },
}

#[derive(Args, Debug)]
pub struct DtnArgs {
    #[command(subcommand)]
    pub command: DtnSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum DtnSubcmd {
    /// display DTN storage state (size used, message counts)
    State,
    /// display DTN configuration (max total size, allowed users)
    Config,
    /// add a storage user (allow this user to deposit DTN messages here)
    Add {
        /// base58-encoded user id
        #[arg(short, long)]
        user_id: String,
    },
    /// remove a storage user
    Remove {
        /// base58-encoded user id
        #[arg(short, long)]
        user_id: String,
    },
    /// set the maximum total DTN storage size in megabytes
    Size {
        /// max size in MB
        #[arg(short, long)]
        size: u32,
    },
    /// (DTN V2) opt this node in / out as a custodian for routed messages
    Custody {
        #[command(subcommand)]
        command: DtnCustodySubcmd,
    },
    /// (DTN V2) send a source-routed custody message
    ///
    /// `data-file` must contain the bytes of an already-signed `Container`
    /// produced by libqaul's messaging layer. Building one from scratch is
    /// out of scope for the CLI today; in practice the Flutter UI emits
    /// these. This command is here so an admin or test harness can replay
    /// a previously-captured container along an explicit custody route.
    SendRouted {
        /// base58-encoded receiver user id
        #[arg(short = 'r', long)]
        receiver_id: String,
        /// path to a file containing the pre-built signed Container bytes
        #[arg(short = 'd', long)]
        data_file: String,
        /// ordered list of custodian user ids (base58, repeatable)
        #[arg(short = 'c', long = "custody", value_delimiter = ',')]
        custody_route: Vec<String>,
        /// seconds until the message expires (0 = no expiry)
        #[arg(short = 'e', long, default_value = "0")]
        expiry_seconds: u64,
        /// maximum number of custody handoffs (0 = libqaul default)
        #[arg(short = 'm', long, default_value = "0")]
        max_handoffs: u32,
    },
}

#[derive(Debug, Subcommand)]
pub enum DtnCustodySubcmd {
    /// enable custody acceptance on this node
    Enable,
    /// disable custody acceptance on this node
    Disable,
}

#[derive(Args, Debug)]
pub struct SubscribeArgs {}

#[derive(Args, Debug)]
pub struct NodeArgs {
    #[command(subcommand)]
    pub command: NodeSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum NodeSubcmd {
    /// prints the local node id
    Info,
}

#[derive(Args, Debug)]
pub struct AccountArgs {
    #[command(subcommand)]
    pub command: AccountSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum AccountSubcmd {
    /// get's and displays the default user account
    Default,
    /// create a new user account with the name {User Name}
    Create {
        /// Specify the username to create an account with
        #[arg(short, long)]
        username: String,
        /// Specify the password to create an account with
        #[arg(short, long)]
        password: Option<String>,
    },
    /// set or change password for the current user account
    Password {
        /// Specify the password to create or change
        #[arg(short, long)]
        password: String,
    },
    /// login to an existing user account
    Login {
        /// Specify the username to create an account with
        #[arg(short, long)]
        username: String,
        /// Specify the password to create an account with
        #[arg(short, long)]
        password: String,
    },
    /// logout from the current user session
    Logout,
    /// check current authentication status (logged in/out, session info)
    Status,
    /// update the local user's signed profile (name / bio / avatar /
    /// preferred custody route). Each field is optional; leaving a flag
    /// out means "no change". Bumps the profile version and re-signs.
    Update {
        /// new display name (omit = unchanged)
        #[arg(short, long)]
        name: Option<String>,
        /// new bio / status text (omit = unchanged)
        #[arg(short, long)]
        bio: Option<String>,
        /// path to new avatar image file (omit = unchanged)
        #[arg(short, long)]
        avatar: Option<String>,
        /// preferred custody route: comma-separated base58 user ids.
        /// Omit to leave unchanged. Pass `clear` to wipe the existing route.
        #[arg(short = 'c', long = "custody-route", value_delimiter = ',')]
        custody_route: Option<Vec<String>>,
    },
    /// export the default user account to a `.qaul_export` archive.
    /// The archive contains the account's private keys.
    Export {
        /// existing directory to write the archive into
        /// (omit = the daemon's storage directory)
        #[arg(short, long)]
        output: Option<String>,
    },
    /// permanently delete the default user account and all of its data
    Delete {
        /// confirm the deletion
        #[arg(long)]
        yes: bool,
    },
    /// restore a user account from a `.qaul_export` archive
    Restore {
        /// path to the `.qaul_export` archive
        #[arg(short, long)]
        archive: String,
    },
}

#[derive(Args, Debug)]
pub struct UsersArgs {
    #[command(subcommand)]
    pub command: UsersSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum UsersSubcmd {
    /// display all users known to this router
    List,
    /// display all online users known to this router
    Online,
    /// search known users by name (an empty query lists all users)
    Search {
        /// name to search for
        #[arg(short, long, default_value = "")]
        query: String,
        /// only include users that are currently online
        #[arg(long)]
        online: bool,
    },
    /// verify user with {User ID}
    Verify {
        /// Specify the User ID to verify
        #[arg(short, long)]
        user_id: String,
    },
    /// block user with {User ID}
    Block {
        /// Specify the User ID to block
        #[arg(short, long)]
        user_id: String,
    },
    /// get the security number for a specific user
    Secure {
        /// Specify the User ID to get security number
        #[arg(short, long)]
        user_id: String,
    },
    /// get detailed information for a single user by their {User ID}
    Get {
        /// Specify the User ID to get details for
        #[arg(short, long)]
        user_id: String,
    },
}

#[derive(Args, Debug)]
pub struct FeedArgs {
    #[command(subcommand)]
    pub command: FeedSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum FeedSubcmd {
    Send {
        /// sends the {FeedMessage} to the network and distributes it to all connected nodes
        ///  * the message is signed and can be validated
        ///  * at least one user needs to be created
        #[arg(short, long)]
        message: String,
    },
    /// displays all feed messages
    List {
        /// displays only feed messages newer than {Feed Message ID}
        #[arg(short, long)]
        feed_message_id: Option<u64>,
    },
    /// displays feed messages with pagination
    Page {
        /// page offset (0 = first page)
        #[arg(short, long, default_value = "0")]
        offset: u32,
        /// maximum number of messages to return
        #[arg(short, long, default_value = "10")]
        limit: u32,
    },
}

#[derive(Args, Debug)]
pub struct GroupArgs {
    #[command(subcommand)]
    pub command: GroupSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum GroupSubcmd {
    /// creates a new group
    Create {
        /// name of the group to create
        #[arg(short, long)]
        name: String,
    },
    /// list all available groups
    List {
        /// page offset
        #[arg(short, long, default_value = "0")]
        offset: u32,
        /// maximum number of groups to return (0 = all)
        #[arg(short, long, default_value = "0")]
        limit: u32,
    },
    /// search groups by name (an empty query lists all groups)
    Search {
        /// name to search for
        #[arg(short, long, default_value = "")]
        query: String,
    },
    /// shows the group information
    Info {
        /// the group id
        #[arg(short, long)]
        id: String,
    },
    /// invite a user to a group
    Invite {
        /// the group id
        #[arg(short, long)]
        group_id: String,
        /// the user to add the group
        #[arg(short, long)]
        user_id: String,
    },
    /// list received pending invitations
    Invited {
        /// page offset
        #[arg(short, long, default_value = "0")]
        offset: u32,
        /// maximum number of invitations to return (0 = all)
        #[arg(short, long, default_value = "0")]
        limit: u32,
    },
    /// accept group invitation
    Accept {
        /// the group id
        #[arg(short, long)]
        group_id: String,
    },
    /// decline group invitation
    Decline {
        /// the group id
        #[arg(short, long)]
        group_id: String,
    },
    /// remove a group member from the group
    Remove {
        /// the group id
        #[arg(short, long)]
        group_id: String,
        /// the user to add the group
        #[arg(short, long)]
        user_id: String,
    },
    /// rename a group
    Rename {
        /// the group id
        #[arg(short, long)]
        group_id: String,
        /// the new name for the group
        #[arg(short, long)]
        name: String,
    },
}

#[derive(Args, Debug)]
pub struct ChatArgs {
    #[command(subcommand)]
    pub command: ChatSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum ChatSubcmd {
    /// sends the {Chat Message} to the user with the ID {Group ID}
    Send {
        /// message to send
        #[arg(short, long)]
        message: String,
        /// the group id to send the message to
        #[arg(short, long)]
        group_id: String,
    },
    /// displays all messages of the conversation with the ID {Group ID}
    Conversation {
        /// the group id to get the conversations
        #[arg(short, long)]
        group_id: String,
        /// the index of the chat to get the messages from
        #[arg(short, long, default_value = "0")]
        index: u64,
    },
    /// search chat messages across all conversations
    Search {
        /// text to search for
        #[arg(short, long)]
        query: String,
    },
}

#[derive(Args, Debug)]
pub struct RouterArgs {
    #[command(subcommand)]
    pub command: RouterSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum RouterSubcmd {
    /// request and display routing table with per module connectivity per user
    Table,
    /// request and display neighbours list of all neighbouring nodes.
    Neighbours,
    /// request and display connections table, with all known connections per connection module.
    Connections,
    /// router_v2 native views: state v1 has no vocabulary for.
    V2 {
        #[command(subcommand)]
        view: RouterV2Subcmd,
    },
}

#[derive(Debug, Subcommand)]
pub enum RouterV2Subcmd {
    /// node identity, propagation form, gateway role, and state counts
    Status,
    /// the v2 routing table: both index spaces, with metric and local_only
    Table,
    /// neighbours with their per-neighbour mirror-dictionary state
    Neighbours,
    /// manifests held for other origins: committed vs advertised version,
    /// and how many delegated users are actually trusted
    Manifests,
    /// this node's own manifest and its outgoing cross-host delegation state
    Delegations,
}

#[derive(Args, Debug)]
pub struct CryptoArgs {
    #[command(subcommand)]
    pub command: CryptoSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum CryptoSubcmd {
    /// display the current CryptoRotation config
    Config,
    /// enable the master rotation switch
    Enable,
    /// disable the master rotation switch
    Disable,
    /// update the CryptoRotation config
    Set {
        /// set volume_messages (rotation volume trigger)
        #[arg(long)]
        volume_messages: Option<u64>,
    },
    /// force a rotation with a specific peer (bypasses triggers)
    Rotate {
        /// libp2p PeerId (base58) of the remote user
        #[arg(short = 'u', long)]
        user_id: String,
    },
    /// print the rotation event log
    Events {
        /// cap the number of events returned
        #[arg(short, long, default_value = "0")]
        limit: u32,
        /// only include events at or after this wall-clock ms
        #[arg(long, default_value = "0")]
        since_ms: u64,
    },
}

#[derive(Args, Debug)]
pub struct ChatFileArgs {
    #[command(subcommand)]
    pub command: ChatFileSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum ChatFileSubcmd {
    /// sends a file to the user with the ID {Group ID} and a {File Description} text.
    Send {
        /// the group id to send the file to
        #[arg(short, long)]
        group_id: String,

        /// the file path
        #[arg(short, long)]
        file: String,

        /// a description for the file to be sent
        #[arg(short, long)]
        description: String,
    },
    /// displays a paginated file history.
    /// The page {offset} and {limit} values are optional. The default values are an offset of 0 and 10 results.
    History {
        /// page offset
        #[arg(short, long, default_value = "0")]
        offset: u32,
        /// page offset
        #[arg(short, long, default_value = "10")]
        limit: u32,
    },
}

#[derive(Args, Debug)]
pub struct TransportsArgs {
    #[command(subcommand)]
    pub command: TransportsSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum TransportsSubcmd {
    /// list every registered transport with its current status
    List,
    /// start the transport (lan, internet, ble)
    Enable {
        /// transport id (`lan`, `internet`, or `ble`)
        #[arg(short, long)]
        id: String,
    },
    /// stop the transport
    Disable {
        /// transport id (`lan`, `internet`, or `ble`)
        #[arg(short, long)]
        id: String,
    },
}

#[derive(Args, Debug)]
pub struct BleArgs {
    #[command(subcommand)]
    pub command: BleSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum BleSubcmd {
    /// request module status and device capabilities
    Info,
    /// start the BLE module (no effect if already running)
    Start,
    /// stop the BLE module (no effect if already stopped)
    Stop,
    /// request counts from the discovered-nodes table
    Discovered,
}

#[cfg(feature = "rtc")]
#[derive(Args, Debug)]
pub struct RtcArgs {
    #[command(subcommand)]
    pub command: RtcSubcmd,
}

#[cfg(feature = "rtc")]
#[derive(Debug, Subcommand)]
pub enum RtcSubcmd {
    /// list active RTC sessions
    List,
    /// request a new RTC session targeted at a group id (16-byte UUID)
    Request {
        /// group id (uuid string)
        #[arg(short, long)]
        group_id: String,
    },
    /// accept a pending RTC session by group id
    Accept {
        #[arg(short, long)]
        group_id: String,
    },
    /// decline a pending RTC session by group id
    Decline {
        #[arg(short, long)]
        group_id: String,
    },
    /// end an active RTC session by group id
    End {
        #[arg(short, long)]
        group_id: String,
    },
}

#[derive(Args, Debug)]
pub struct AuthArgs {
    #[command(subcommand)]
    pub command: AuthSubcmd,
}

#[derive(Debug, Subcommand)]
pub enum AuthSubcmd {
    /// log in with username + password; daemon issues a session token
    Login {
        #[arg(short, long)]
        username: String,
        #[arg(short, long)]
        password: String,
    },
    /// log out of the current session
    Logout,
    /// show current session status (logged-in user, expiry)
    Status,
}
