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

Each computer has a short name, its **site**, which every command below
uses.

| Computer | Site | Where | Region | Test 2 | Half | Full |
|---|---|---|---|---|---|---|
| Main server (test.qaul.net) | `server` | Data centre | The servers S1-S4 and a city's districts | 20 | 114 | 224 |
| Laptop 1 | `home` | Home | Countryside: villages, a coastal chain, an island; people abroad (not in the full world) | 20 | 80 | 140 |
| Laptop 2 (chaika) | `chaika` | Another country | Towns; people abroad | 20 | 170 | 360 |
| Desktop (Argon) | `argon` | Another country | A camp, in parts; people abroad | 20 | 135 | 270 |
| | | | | **80** | **499** | **994** |

- **People abroad** are phones alone on mobile data. They run on the home
  computers, so their connection to a server really crosses the Internet. In
  the full world they run on chaika and argon only, which keeps Laptop 1 to
  140 devices.
- **The numbers stay under what each computer carried** in "Measure each
  computer". That test had villages of 50; here a gateway knows the whole
  world. So the half world comes first, to see the real load before the full
  one.
- **No radio network has more than 75 people.** One network of 250 (Test 1)
  and one of 220 (15 December) overloaded the main server, because qaul's
  routes went in circles in them ([`REPORT-summary.md`](../REPORT-summary.md),
  section 6). Until that is fixed, the city is four districts of 55 and the
  camp four parts of 57 or 58, each its own radio network with its own
  gateways and no radio link to the others. The towns stay at 75.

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

- **The test reads this list.** `site.sh` opens the servers' ports to these
  addresses only, so a computer missing from it can't connect.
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
## Run the test

The test runs in three sizes, always in this order. Each must pass twice
before the next one. A first rehearsal with only two computers comes before
them.

| World | Devices | What it shows |
|---|---|---|
| `scale-pair` | 40, 20 on the main server and 20 on `home` | A rehearsal of the connections between computers with only those two: the other two computers aren't needed |
| `scale-plumb` | 80, 20 per computer | The connections between computers work: firewalls, home routers, clocks, logs |
| `scale-half` | 499 | How the world forms at half size, and the real load on each computer |
| `scale-full-pair` | 364, 224 on the main server and 140 on `home` | The full world's city, four districts of 55, and the countryside, with only those two computers |
| `scale-full` | 994 | The whole world |

Every computer runs the same three commands. Only the site name differs
(see "The four computers"). Below, `WORLD` is the world and `SITE` this
computer's site, for example `scale-plumb` and `chaika`.

### 1. Agree on a commit and a time

- **One commit for everyone.** Pick the commit to test: the first 8
  characters of `git rev-parse HEAD` on test/v2-router, called `COMMIT`
  below. On every computer:

  ```sh
  cd ~/qaul-scale && git checkout test/v2-router && git pull
  git rev-parse --short=8 HEAD          # must print COMMIT
  cd rust && cargo build --release -p qauld -p qauld-ctl
  ```

- **One time for everyone,** in UTC, at least 10 minutes away, for example
  15:30. Every computer connects at that moment.
- **The main server's list** (step 5) holds every home computer's current
  address.

### 2. Start this computer's devices

On the main server first, then on the others, any time before the agreed
time:

```sh
cd ~/qaul-scale/tests/integration/world
sudo ./site.sh up WORLD SITE -r COMMIT
```

`-r` makes sure this computer runs the agreed commit. The command:
- starts this computer's devices and switches the servers' LAN off;
- on a home computer, gives its gateways a way out to test.qaul.net, and
  checks each of them reaches it;
- on the main server, opens the servers' ports to the home computers on its
  list.

It ends with `up: N devices on SITE`. If it stops earlier, the line before
says why. Warnings about the clock or an old build matter: fix them before
the run.

### 3. Connect at the agreed time

On every computer, a few minutes before the agreed time:

```sh
sudo ./site.sh dial WORLD SITE 15:30
```

It waits until 15:30 UTC, then connects this computer's gateways to the
servers. Then it checks this computer's devices for up to 10 minutes (30 in
a world over 200 devices), with a progress line every minute:
- every connection to and from this computer is up;
- the right devices are gateways;
- no two radio networks merged;
- members know only the people in their own network;
- every gateway knows everyone in the world who can be reached.

Then it sends messages, at the agreed time plus the check's window plus 5
minutes (35 minutes after 15:30 in a world over 200 devices, 15 in a
smaller one). By then every computer's check is over. `dial` prints the
time when it starts. Every computer works out the same list of pairs from
the world, and does its own half of each, at the same moment:
- the sender's computer looks the recipient up by name on one of its own
  gateways, creates a group, invites them, waits until they join, and sends
  5 messages, 2 seconds apart;
- the recipient's computer accepts the invitation and collects the messages,
  with qaul's own sent and received times.

The pairs: inside one radio network, between two networks on one computer,
every direction between computers, to and from people abroad, from a
community with no gateway of its own, and from the island, which is
expected not to arrive. This takes a few minutes, and prints this
computer's half of each pair. `-m 0` skips the messages; `-m 10` sends 10
per pair. Every computer must give the same `-s`, if any, so they all start
together.

It ends with this computer's load since `up` (see below), then
`SITE: dial ok, check passed`, or with what failed. The devices keep running.

Each computer also notes its bytes over the real Internet at the dial,
after the check, before and after the messages, and at `finish`.

From `up` to `finish`, every computer records its load every 30 seconds:
load, free memory, the memory qaul uses, and free disk. In another terminal,
`sudo ./site.sh status` shows the latest.

### 4. Finish and send the result

When every computer has printed that last line:

```sh
sudo ./site.sh finish
```

It keeps every device's log, checks them again, takes everything down and
packs one file. Its last line says which file to send, for example
`~/qaul-scale/tests/integration/runs/scale-plumb-chaika-v2-20261214T153012Z.tgz`.
The file holds logs and results, no keys. Kindly send it back.

### 5. Put the results together

With the files from all four computers, on one computer:

```sh
./merge_runs.py scale-plumb-*.tgz
```

It puts the four archives together and checks what no single computer can:
- every computer ran the same commit, with qaul built from it;
- their clocks agreed, and they connected at the same time;
- each connection between computers reached the right device.

It prints one line per computer and each computer's peak load. Then:
- **messages**, both ends of every pair joined: by kind and by direction
  between computers, how many arrived, how long the first message and the
  later ones took, how long the invitation took and the recipient took to
  join, then every pair that didn't get through and where it stopped. A
  time between two computers includes the difference between their clocks;
  the clocks as each computer read them at `up` are listed;
- **data over the real Internet**, from each computer's own counters, while
  the world formed, once it had settled, and during the messages;
- **qaul's routing data per device**, from each device's own counters, for
  the same three windows, and how much extra the messages cost.

It ends with any problem found. `../lab/overhead.py` on the merged folder
gives the routing data in full detail, kind by kind.

### If something goes wrong

- `sudo ./site.sh status` shows what is running.
- `sudo ./site.sh finish` always cleans up, even after a failure, and keeps
  the logs.
- A computer that connects late is fine: qaul retries every 10 seconds, and
  the check waits up to 5 minutes for every connection (10 in a world over
  200 devices).
- **A home computer's address changed** (its connection dropped, or it moved
  to another network): the main server drops its connections from then on.
  Find its new address (`curl -4 -s https://ifconfig.me`), then on the main
  server, also during a run:

  ```sh
  sudo ./site.sh admit NEW_ADDRESS
  ```

  Its devices reconnect within 10 seconds.
- **A home computer's devices can't reach the server** at `up` ("no ping
  answer"): another firewall on that computer drops forwarded traffic. If it
  is Docker's, `up` prints the two commands that let the test through.
