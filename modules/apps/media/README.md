# Media downloads

`dlm` downloads music, `dlv` downloads videos. Both pass further options to yt-dlp.

```sh
dlm <URL>                 # music, also: dl m, download music
dlv <URL>                 # video, also: dl v, download video
dlv -w <URL>              # small MP4 for WhatsApp
dlv --original <URL>      # keep the source codecs
dlv -S "res:1080" <URL>   # any yt-dlp option
dlm -v <URL>              # show yt-dlp, FFmpeg and ingestion output
```

| | Music | Video |
| --- | --- | --- |
| Folder | `~/sync/music/_unsorted/`, then the library | `~/Downloads/videos/` |
| Format | Opus | AV1 + Opus in WebM |

- **Files:** work happens in `~/.cache/phoenix-media/`; only complete, checked files reach
  the folders above. Existing files are never overwritten. `--keep-video` keeps the
  working files.
- **Retries:** connection errors are retried twice, after 1 and 5 seconds, and only for
  items that are not finished.
- **Logs:** `~/.local/state/phoenix-media/`, readable by the user only. They can contain
  temporary signed media addresses.
- **X/Twitter:** only the first video of a post, because the extractor also returns quoted
  posts. `--playlist-items` overrides it. Not applied when a command mixes providers;
  yt-dlp has one limit for all.
- **Metadata:** the title, artist, upload year, address and picture of the source. Unknown
  values stay empty. Thunar shows the year 2006 for videos: its media-tags plugin
  substitutes it when TagLib finds no year, even when the tag in the file is right.

## Music library

`media-ingest.py` runs from yt-dlp's `after_move` hook, so there is no folder watcher.
It fingerprints the file, asks AcoustID and MusicBrainz, writes their tags and moves the
file to `~/sync/music/<artist>/<album>/`.

Everything uncertain goes to `_unsorted/_review/` with its original tags: no match, a weak
or ambiguous one, a missing key, a service that fails. That is a successful download.
Unreadable audio and a failed move are errors. Picard is installed to sort `_review` by hand.

A match is accepted when it is hard to get wrong. The numbers are conservative choices,
not measured probabilities:

- **Recording:** a fingerprint score of at least 0.90, and either a single candidate or a
  lead of 0.12. Otherwise title and artist must decide it clearly. Text never rescues a
  weak fingerprint, and words such as live or remix count.
- **Album:** only when the recording has a single release or the source names it. Without
  one the file goes directly into the artist folder.
- **Genre:** at least two votes, and half as many as the top genre; at most five.

Playlists belong in `~/sync/music/_playlists/` and must be written after files moved.

AcoustID needs an application key, stored in the login keyring:

```sh
phoenix-secret set acoustid     # also: check, delete
```

`check` confirms that a key is stored, not that AcoustID accepts it.

## Codecs

[`codec-policy.json`](codec-policy.json) selects the source, preferring one that already
has the wanted codec. Such streams are copied. The rest is converted:

- **Audio:** Opus VBR, at most `phoenix.media.audioBitrateKbps` (160) and never above the
  bitrate of the source stream.
- **Video:** [ab-av1](https://github.com/alexheretic/ab-av1) searches the quality level on
  samples, then the file is encoded once, on the graphics card when it can. The result must
  reach VMAF 95 and be no larger than the source; otherwise the original is kept. The search
  aims for 96, because the whole file can score a little below its samples. A fixed quality
  level instead made a compressed clip 47% larger.
- **WhatsApp:** H.264 Main without B-frames, up to 720p, AAC, following
  [its supported formats](https://developers.facebook.com/documentation/business-messaging/whatsapp/business-phone-numbers/media#supported-media-types).

Embedded subtitles and attachments are not copied. HDR and 4K sources have not been tried.

Order of the steps: convert, metadata, artwork, play the whole file once, move, ingest.
The reasons are in the [agent rules](AGENTS.md), the tests in [tests/](tests/README.md).
