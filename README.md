# Attic

**Clean up your photos without uploading them.** A free Mac app for your Apple
Photos library. It finds duplicates, picks the best of your retakes, and pulls
the best shots out of every event.

**[Download Attic for Mac](../../releases/latest/download/Attic.dmg)**
· macOS 15+ · Apple Silicon · free and open source

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/demo/retakes-dark.gif">
  <img alt="Attic suggesting the best of five tries at a photo, then letting the other eleven go at once" src="docs/demo/retakes-light.gif">
</picture>

- **Private.** Your photos never leave your Mac. No account, no AI company,
  and macOS itself stops Attic from reaching the internet.
- **Fast.** About 1,500 real photos, ready to review about 15 seconds after
  opening the app (M4).
- **Careful.** It suggests and you decide. Nothing is deleted until you say so,
  Photos asks once more, and deleted photos can be restored for 30 days.

## Private, and you can check

Many tools that tidy photos send them to an AI model on someone else's
computer. Attic uses the photo analysis Apple builds into macOS, on your Mac's
own chip.

You don't have to take that on trust. Attic runs in the Mac's app sandbox and
has no permission to use the network, so macOS refuses any connection it tries.
See for yourself:

```sh
/Applications/Attic.app/Contents/MacOS/Attic --privacy-check
```

```
internet: blocked
sandbox: app.attic.mac
```

Two things do go through Apple, and only when you ask:

- **Exporting a photo that's only in iCloud.** Photos downloads the original
  for you, the same as when you open it there.
- **"Name places with Apple Maps"**, off by default. It sends each event's
  approximate location, never a photo, to Apple to get its name.

Exported photos keep their date and location and nothing else: no camera, lens
or serial numbers.

## Fast

Measured on an Apple M4 with `Attic --bench`, which anyone can run. It
uses made-up photos:

| | 5,000 photos | 20,000 photos |
|---|---|---|
| Find every look-alike | 0.03 s | 0.34 s |
| Reopen a library it has seen | 0.07 s | 0.3 s |
| One decision, saved and redrawn | 0.03 s | 0.13 s |

The first look at each photo takes about 10 ms, six at a time. After that,
only new and edited photos are looked at again.

## What it does

**Retakes.** You took five to get one where the dog sat still. Attic
groups the tries, suggests the one to keep, and says what's wrong with the
rest. If you agree, press **Looks right**. If not, click a photo to switch it
between staying and going, or keep them all.

**Duplicates.** The same photo came back from a WhatsApp group, a friend's
AirDrop and a second import. Attic finds copies even years apart and keeps the
full-size original.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/duplicates-dark.png">
  <img alt="Duplicates: each full-size original is framed to keep, its small re-saved copy is faded" src="docs/screenshots/duplicates-light.png">
</picture>

**Best of.** Attic splits your library into events, such as a birthday, a
concert or a week at the beach, and suggests three photos from each. The ones
you tick go to one folder, ready for a photo book, the family group, or an assistant you'd rather
not show your whole library.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/demo/best-of-dark.gif">
  <img alt="Picking a fourth photo from three days at the beach and exporting all four" src="docs/demo/best-of-light.gif">
</picture>

**One careful delete.** Photos you let go wait in **Ready to delete**, each
next to the one you're keeping instead. Change your mind about any of them,
then delete the rest together.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/marked-dark.png">
  <img alt="Ready to delete: every photo you let go, with the one kept instead in its corner, a Keep this one button, and one Delete button" src="docs/screenshots/marked-light.png">
</picture>

Using iCloud Photos? Deleting here deletes on your iPhone and iPad too, since
it's the same library.

The photos above are the demo library: public-domain pictures from StockSnap,
with thanks to [the people who took them](Resources/Demo/CREDITS.md).

## Install

1. [Download Attic.dmg](../../releases/latest/download/Attic.dmg), open it, and
   drag Attic to **Applications**.
2. Open Attic. macOS will say it can't verify the app, because Attic isn't
   in Apple's paid developer programme. Click **Done**, then go to **System
   Settings › Privacy & Security**, scroll down to Security, and click **Open
   Anyway**. You only do this once per version.

   ![The warning: click Done. Then in System Settings, Privacy and Security, click Open Anyway](docs/first-launch.svg)
3. Choose **Try it on demo photos** to look around first, or **Look through my
   photos** to start. macOS then asks whether Attic may use your library.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/welcome-dark.png">
  <img alt="The welcome page, with buttons to look through your photos or try the demo" src="docs/screenshots/welcome-light.png">
</picture>

To update, quit Attic and drag the new version over the old one. Your
decisions stay.

Rather not click through the warning? Download it with
`gh release download -R <owner>/attic -p Attic.dmg`, or
[build it yourself](#build-it-yourself).

## What it doesn't do

- There's no chat box. You review groups, and it remembers what you decided.
- It won't judge a one-off photo. It only compares photos that look alike.
- Videos aren't looked at. Photos that are only in iCloud, with no preview on
  this Mac, aren't either, and the sidebar says how many.
- It's for Macs with Apple Silicon. There's no iPhone or Windows version.

## Build it yourself

Needs the Xcode Command Line Tools (`xcode-select --install`), not Xcode.

```sh
./check.sh               # tests, the real window, every control, the privacy check
./deploy.sh              # build and install to ~/Applications
scripts/screenshots.sh   # regenerate every picture on this page
```

[AGENTS.md](AGENTS.md) explains how it works and how it's tested.

## License

MIT. See [LICENSE](LICENSE). The demo photos are public domain (CC0).
