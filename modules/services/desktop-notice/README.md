# Desktop notices

A background job that fails only in the journal fails unseen. A module names its services,
and the desktop shows a notice when one ends in failure:

```nix
phoenix.desktopNotice.failures.nix-gc = "The weekly cleanup failed";
```

- Name jobs whose failure needs a person, not every service. A service that retries by
  itself reports only after the last attempt.
- `serviceConfig` is the sandbox for other services that only send a notice: they run as
  the desktop user and see nothing of the home folder but the session bus.
- Without a desktop session the notice is lost; the journal keeps the reason.
- `tests/notice.nix` stops a real service in a VM and receives the notice.
