# Phoenix Letter

**Write your letter as plain text. Get a clean German business letter as a PDF, ready for the
window envelope.**

![Status: in daily use](https://img.shields.io/badge/status-in_daily_use-2f855a)
![Tested with Typst 0.14.2](https://img.shields.io/badge/tested_with-Typst_0.14.2-4a7fa5)
[![Licence: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/licence-PolyForm_Noncommercial-6b7280)](LICENSE.md)

<a href="docs/example.typ"><img src="docs/example.png" width="560" alt="Example letter with sender, address window, date, subject and body text"></a>

---

## ✨ What gets better for you

- ✉️ **The address fits the window.** Sender, recipient, fold marks and page numbers sit where
  the German letter layout (DIN 5008, form B) wants them. You don't move any boxes.
- 📝 **You only write.** Type in [Typst](https://typst.app), or in Markdown with
  [Obsidian](docs/OBSIDIAN.md). Date format, closing name and spacing take care of themselves.
- 📖 **Easy to read.** Even margins, German hyphenation, and no heading left alone at the end
  of a page.
- ♿ **Made for screen readers too.** Title, headings and links are marked in the PDF. The test
  letters pass the PDF/UA-1 checks of Typst and veraPDF.
- 🛟 **No half-finished letters.** If the sender or recipient is missing, you get a clear message
  instead of a wrong PDF.
- 🔒 **Your letters stay with you.** The PDF is created on your own computer.

---

## 🚀 Getting started

1. Install [Typst](https://github.com/typst/typst#installation) 0.14 and the free font
   [Liberation Sans](https://github.com/liberationfonts/liberation-fonts/releases).
2. Put this repository into Typst's folder for local packages. On Linux that is
   `~/.local/share/typst/packages/local/phoenix-letter/0.1.0`. For other systems see
   [package folders](https://github.com/typst/packages#local-packages).
3. Save this as `letter.typ`:

   ```typst
   #import "@local/phoenix-letter:0.1.0": phoenix-letter
   #show: phoenix-letter.with(
     sender: (name: "Erika Beispiel", address: "Musterstraße 12, 12345 Musterstadt"),
     recipient: [Stadtverwaltung Musterstadt\ Rathausstraße 1\ 12345 Musterstadt],
     subject: "Danke für den neuen Stadtpark",
     date: "19.10.2026",
   )
   Sehr geehrte Damen und Herren,

   der neue Park ist wunderschön geworden.

   Mit freundlichen Grüßen
   ```

4. Run `typst compile letter.typ`. The first time, Typst also downloads the layout package
   [Letter Pro](https://github.com/Sematre/typst-letter-pro).

You prefer Markdown? [Letters from Obsidian](docs/OBSIDIAN.md) shows how.

---

## ⚖️ Good to know

- The fixed words on the page, such as "Datum" and "Seite 1 von 2", are German.
- The layout follows DIN 5008 form B but is not certified. Print one letter and check it with
  your envelopes before you send many.
- It is made for letters, not for invoices or letterheads with a logo.

---

## 💬 Licence and help

**Free for noncommercial use.** Commercial licences are coming soon. Need it earlier?
[Contact me](https://github.com/v-avuso) for free temporary permission.

Private people, schools, charities and public authorities can use it for free under the
[PolyForm Noncommercial License 1.0.0](LICENSE.md). The parts by others keep
[their own licences](THIRD-PARTY.md).

Something looks wrong? Bug reports are very welcome,
[no code needed](CONTRIBUTING.md).

---

## 📚 More

- [All options of the template](template/README.md)
- [Letters from Obsidian](docs/OBSIDIAN.md)
- [How it is built and tested](docs/TECHNICAL.md), and [why it looks the way it does](template/DOCU.md)
- [Ideas for later](VISION.md)

Developed inside [Phoenix](https://github.com/v-avuso/phoenix-os-config).
Its own repository is a copy that follows every change.

Required Notice: Copyright 2026 V (https://github.com/v-avuso)
