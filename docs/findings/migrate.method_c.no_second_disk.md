# migrate.method_c.no_second_disk

<!-- finding-meta
{"id": "migrate.method_c.no_second_disk", "kind": "renamed", "title": "Finding id renamed", "tool": "lamboot-migrate", "tools": ["lamboot-migrate"], "replaced_by": "migrate.method_c.carrier_refused", "last_release": "0.9.2", "removed_in": "0.10.0", "url": "https://lamco.ai/products/lamboot-tools/findings/migrate.method_c.no_second_disk/", "needs_review": false}
-->

This finding id is renamed: lamboot-tools 0.9.2 printed it, and 0.10.0 doesn't.
The finding to look for now is [`migrate.method_c.carrier_refused`](migrate.method_c.carrier_refused.md).

## Facts

- Status: Renamed
- Tool: `lamboot-migrate`
- Last printed by: 0.9.2
- Not printed since: 0.10.0
- Replaced by: [`migrate.method_c.carrier_refused`](migrate.method_c.carrier_refused.md)

## What changed

In 0.9.2: Critical, fail: "Method C requires a second block device as the ESP-carrier", printed by lamboot-migrate when --method C found no second disk.

In 0.10.0: Method C is built in 0.10.0. lamboot-migrate reports migrate.method_c.carrier_refused when the disk for the new ESP can't be used or none was named; name an empty disk that isn't the root disk with --esp-disk.

## What to do

A script that matches on `migrate.method_c.no_second_disk` needs to match `migrate.method_c.carrier_refused` for 0.10.0 and later. A script that has to read both versions can match either id. The full list of renamed and retired ids is in [aliases.json](aliases.json).
