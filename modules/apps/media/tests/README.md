# Media tests

`tests/run modules/apps/media` runs them with the packaged programs from
[`runtime.nix`](runtime.nix), so nothing is skipped.

- **`test_pipeline.py`:** real yt-dlp and FFmpeg, from source to `_review`. Only the
  quality search is replaced by fixed results.
- **`test_codecs.py`:** conversion, exact copies, geometry, and cleanup after failures.
- **The others:** command line, progress, matching and routing with fake services.

Not covered: encoding on the graphics card, the real quality search and the installed
commands. Try `dlv` on a real clip after changing them.
