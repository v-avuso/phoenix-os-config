# Vision

Phoenix aims to make a personal workstation easy to understand, secure in daily
use, and recoverable after configuration failure, disk loss, or replacement.
This is direction for future work, not an implementation checklist or a promise
that the current machine already provides every property.

## Why "Phoenix"

A phoenix renews itself instead of aging. Most systems accumulate leftovers
over the years: registry entries on Windows, unknown folders in the Linux home
directory, settings of apps removed long ago. Phoenix aims for a system that
stays as clean on day 1000 as on day one, and that can be rebuilt from its
repository at any time.

## App capsules

- **One capsule per app:** each application runs in its own sandbox, and its
  view of the home directory maps to a private capsule folder. Every file it
  creates lands there, so it is always clear which data belongs to which app.
- **Archive on uninstall:** removing an app moves its capsule to an archive with
  all its artifacts. Settings can be kept indefinitely at little cost. Caches can
  be deleted automatically or on request. Reinstalling can restore the capsule.
- **Delete when sure:** archived capsules can be removed completely once they are
  no longer wanted.

Capsules build on the sandboxing work below. Setting this up is a one-off
effort that keeps paying off afterwards.

## Zero-trust containment

- **Least privilege:** an application should not even see files that are none
  of its concern, admin rights or not.
- **Agents in sandboxes:** run agents in sandboxes (OpenShell or comparable)
  wherever that is a real benefit, in addition to the privileged broker and
  deployment review that already exist.
- **Reviewed network policy:** stronger application isolation and outbound rules
  that protect everyday use without constant approval prompts.

## Cleanup tool

One place to review and apply cleanup options, for example deleting caches of
archived capsules or system generations older than a week.

## Reusable modules

Proven modules get repositories of their own, which people and agents find more easily.
They stay part of Phoenix: all work happens here, and the repositories follow with their
full history. See [published modules](ARCHITECTURE.md#published-modules).

## Any computer

The same configuration on different hardware, described only by files generated on that
computer.

## Continuing goals

- **Recovery:** tested independent backups, encrypted private bootstrap
  material, and a practical restore procedure. An optional recovery image only
  when it improves that procedure.
- **Explicit ownership:** clear boundaries between the system, user settings,
  application state, credentials, and hardware safety mechanisms.
- **Experimentation:** interactive settings changes with reviewed promotion
  into Nix, so experimentation remains easy and lasting intent stays versioned.
- **Replaceable components:** desktop, login, and application choices that can
  change without spreading their assumptions across the repository.

Keep concrete proposals in the task backlog. Update operational documentation
when behavior is implemented. Preserve significant decisions in commit bodies
and relevant code comments rather than a second chronological decision log.
