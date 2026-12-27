# Fixtures

`lab/9001.conf` and `lab/9003.conf` are the raw `/etc/pve/qemu-server` files of two guests on a
Proxmox VE 9.3.1 node (the nested lab, 2026-12-25; `lab-captures/pve-nested-batch1.tgz` in
lamco-admin, `E-config/`). 9003 has two snapshot sections and a description with notes. The
SeaBIOS guests in the tests are these files with the `bios`, `efidisk0` and `machine` lines
removed, which is how Proxmox stores a SeaBIOS guest. No real `pvesh` output exists yet;
`support/fake-pvesh` follows the API documentation and the lab compares it with a node (L54).
