<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Twin counterpart contract (multiple counterparts)

Copy this file to the root of the repository that adopted the twin workflow,
name it `TWIN_COUNTERPART.md`, and fill in every section. This is the only place
where the twin helpers' repository-specific facts may live; nothing under the
twin folder may hardcode them.

Delete the guidance under each heading once the heading is filled in. Delete
§3 and the `counterpart` field's guidance when the port has one reference.

## 1. Roles

- **Port (code under test):** `<the implementation being verified>`
- **Counterparts (read-only):** one entry per reference, named as the registry's
  `counterpart` field spells it:

| Counterpart | What it is | Registry items |
|---|---|---|
| `<name>` | `<one line>` | `<ID range or list>` |
| `<name>` | `<one line>` | `<ID range or list>` |

## 2. Checkouts and paths

| What | Path | Read-only? |
|---|---|---|
| Port checkout | `<path>` | no |
| `<counterpart>` checkout | `<path>` | yes |
| `<counterpart>` checkout | `<path>` | yes |
| Evidence root | `<path>/runs` | git-ignored |

## 3. Legs

Names must match the `legs` object in `TWIN-VERIFICATION.json`. All counterparts
share one pair of leg names; the `counterpart` field says which reference a
given item's reference leg drives.

| Role | Leg name | How to start | How to stop |
|---|---|---|---|
| Reference | `<leg>` | `<command>` | `<command>` |
| Port | `<leg>` | `<command>` | `<command>` |

## 4. Seats

One seat per checker. List them exactly as the registry's `seats` array does.

| Seat | Display | Profile / state dir | Port instance | Reference instance |
|---|---|---|---|---|
| `<seat-1>` | `:<n>` | `<path>` | `<how>` | `<how>` |
| `<seat-2>` | `:<n>` | `<path>` | `<how>` | `<how>` |

Rules the contract must state, because a checker cannot infer them:

- How to create and hold a seat's display, and the fact that it dies with the
  process that created it.
- Which window manager, if any, the seat needs before window placement works.
- The window/screen size every capture on that seat uses.

## 5. Fork and action commands

Per counterpart, because the reference commands differ even when the port's do
not.

### `<counterpart>` — reference leg

- Fork: `<command or tool calls>`
- Action + capture: `<command or tool calls>`

### Port leg

- Fork: `<command or tool calls>`
- Action + capture: `<command or tool calls>`

Prefer the repository's own wrappers. `twin_item.sh capture` exports
`TWIN_SHOT_PATH`; a capture command should write its frame there.

## 6. Capture rules

- Viewport/size both legs: `<size>`
- Frame format: `<png/etc>`
- How a checker reads a frame: `<describe-and-compare / numeric diff helper>`
- Where a reference frame comes from when it is archived rather than fresh:
  `<path>`
- The numeric comparison helper, if any, and its invocation:
  `<command>`

## 7. Environment rules

- Profile/state reset per item: `<how>`
- Fixtures: `<what each leg is pointed at, and how a fixture is prepared>`
- Required environment variables or flags: `<list>`
- Ports, window titles, renderer settings: `<list>`
- What must never be written by a run: `<paths>`

## 8. Accepted differences

Differences that are accepted rather than fixed (platform chrome, font
rendering, timing, framework identity) and their reason:

- `<difference>` — `<reason>`

## 9. Adding another counterpart

State here what a future counterpart needs *in this repository*: a new §1 row,
a new §2 path, a new §5 subsection, and items carrying its `counterpart`
name. If the new reference needs its own deployment shape or has no desktop at
all, say which of WORKFLOW §2's exceptions applies and what it changes.
