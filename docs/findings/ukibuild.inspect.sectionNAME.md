# ukibuild.inspect.sectionNAME

<!-- finding-meta
{"id": "ukibuild.inspect.sectionNAME", "kind": "family", "title": "<title>", "tool": "lamboot-uki-build", "tools": ["lamboot-uki-build"], "category": "uki", "severities": ["info"], "statuses": ["pass"], "remediation": "none", "risks": [], "since": "0.7.6", "since_is_floor": true, "url": "https://lamco.ai/products/lamboot-tools/findings/ukibuild.inspect.sectionNAME/", "needs_review": false, "pattern": "ukibuild.inspect.section<name>", "placeholder": "NAME", "instances": 0}
-->

This page covers a family of ids. In `ukibuild.inspect.sectionNAME`, `NAME` is the PE section name, including its leading dot (.linux, .initrd).

One section of the UKI, with its size and, for text sections such as .osrel, .cmdline and .uname, its content.

## Facts

- Tool: `lamboot-uki-build`
- Category: `uki`
- Severities it can have: info
- Statuses it can have: pass
- Emitted from: `tools/lamboot-uki-build`
- Since: 0.7.6 or earlier

## What the tool reports

| Severity | Status | Title | Message |
|---|---|---|---|
| info | pass | `<title>` |  |

Text in angle brackets is a value the tool fills in when it runs.

## How the tool decides

`inspect` reads the section table of the file. Each section gets an info finding.

## What to do

Nothing needs fixing: this finding reports a state, not a fault.

## What the tool won't do for you

This finding comes from a check that only reads. It changes nothing on the system.

## Related findings

- [`ukibuild.inspect.header`](ukibuild.inspect.header.md)
