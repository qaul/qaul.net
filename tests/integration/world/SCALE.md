# Running qaul with 1,000 devices

This test runs qaul on about a thousand simulated devices, spread over four
computers in two countries. Each computer plays one region of the world. The
regions reach each other over the real Internet, as real communities would.

It shows how qaul behaves at this size:
- how long the network takes to form;
- how much data each device uses;
- whether messages arrive;
- what happens when part of the network fails.

## How it is set up

- **One computer, one region.** Each computer runs one region, such as a city,
  a camp or the countryside. Inside a region, devices reach each other by
  simulated radio.
- **Gateways.** A few devices in each region are gateways, which connect the
  region to the Internet.
- **One server in the middle.** Every gateway connects to the servers on the
  main server, test.qaul.net. Computers at home can only make outgoing
  connections, so they never connect to each other directly. A message from
  the towns to the camp goes out to the main server and back.
- **The same qaul everywhere.** Every computer runs the same build of qaul,
  and the regions join at an agreed time.

## The four computers

| Computer | Where | Region | Devices |
|---|---|---|---|
| Main server (test.qaul.net) | Data centre | A city district, the servers, and people abroad | about 350 |
| Laptop 1 | Home | Countryside: farming villages, a coast and an island | about 200 |
| Desktop | Another country | A camp | about 200 |
| Laptop 2 | Another country | Four towns | about 250 |

This split is a first draft. The final numbers depend on how much each
computer can carry.

## Before you start

Do steps 1 to 4 once on every computer, and step 5 once on the main server.
The commands are for Debian or Ubuntu. Other systems have the same packages
under similar names.

### 1. Install the tools

```sh
# Basic tools
sudo apt install git curl build-essential protobuf-compiler python3 iproute2 iputils-ping nftables

# Rust, to build qaul
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
```

### 2. Get qaul and build it

```sh
# Get the code
git clone https://github.com/qaul/qaul.net ~/qaul-scale
cd ~/qaul-scale && git checkout test/v2-router

# Build qaul and its control tool (this takes a while)
cd rust && cargo build --release -p qauld -p qauld-ctl

# Make both available to the lab
sudo ln -sf ~/qaul-scale/rust/target/release/qauld /usr/local/bin/qauld
sudo ln -sf ~/qaul-scale/rust/target/release/qauld-ctl /usr/local/bin/qauld-ctl
```

### 3. Get meshnet-lab

meshnet-lab simulates the radio network on one computer.

```sh
# Get it
git clone https://github.com/qaul/meshnet-lab ~/meshnet-lab

# Keep each device's log (by default it is thrown away)
sed -i 's|> /dev/null 2> /dev/null|> "$DIR/qauld.out" 2> "$DIR/qauld.err"|' ~/meshnet-lab/protocols/qaul_start.sh
```

### 4. Keep the clock right

```sh
# Should print NTPSynchronized=yes
timedatectl show -p NTPSynchronized

# If not, turn time sync on
sudo timedatectl set-ntp true
```

### 5. Let the home computers in (main server only)

The main server only accepts the test's connections from the computers on its
list.

On each of the other three computers, find its public address:

```sh
curl -4 -s https://ifconfig.me; echo
```

On the main server, create the list once. The test uses UDP ports 9300 to
9309. The server's own simulated devices are let through as well.

```sh
sudo nft -f - <<'EOF'
table inet qaul_scale {
  set homes { type ipv4_addr; }
  chain in {
    type filter hook input priority filter; policy accept;
    iifname "lo" accept
    iifname "qh-*" accept
    udp dport 9300-9309 ip saddr @homes accept
    udp dport 9300-9309 drop
  }
}
EOF
```

Then add each address you found:

```sh
sudo nft add element inet qaul_scale homes '{ 203.0.113.10 }'
```

Check the list:

```sh
sudo nft list set inet qaul_scale homes
```

- **Addresses can change.** Home addresses change from time to time. Check
  them again before each run, and add any new one.
- **The list doesn't survive a restart.** If the server restarts, create it
  again.
- **Removing it.** `sudo nft delete table inet qaul_scale` takes it all away.

## Measure each computer

Before the big run, find out how many devices each computer can carry. Each
computer only measures itself, so they can all do this at the same time.

```sh
cd ~/qaul-scale/tests/integration/world
sudo ./measure.sh
```

It tries 100, then 200, then 300 devices, in villages of 50 with no Internet.

At the end it prints a table with one row per size, and a last line such as
"It can carry about 200 devices". Kindly send me the table it printed on your terminal.

A size is too much if one of these happens:
- less than 20 % of memory stays free;
- the CPU is more than 80 % busy while the network forms;
- one ping in ten takes longer than 10 ms.

If the network doesn't form within 10 minutes while the computer is fine, the
row says "did not form" and the test stops there. That is a problem in qaul
or the test, not the computer's limit; the lines above the table say which
people were missing. Send those too.

If you wish, you can try to test bigger ones:

```sh
sudo ./measure.sh 400 500
```