[![AUR](https://img.shields.io/badge/AUR-install-blue?style=for-the-badge&logo=ArchLinux)](https://aur.archlinux.org/packages/mpv-mpvacious/)
[![Chat](https://img.shields.io/badge/chat-join-green?style=for-the-badge&logo=Telegram&logoColor=green)](https://ajatt.top/blog/join-our-community.html)
[![Support](https://img.shields.io/badge/support-developer-orange?style=for-the-badge&logo=Patreon&logoColor=orange)](https://ajatt.top/blog/donating-to-tatsumoto.html)

https://github.com/user-attachments/assets/466d1aa7-c7d1-4ea2-a296-0835d3700962

# mpvacious

Mpvacious is a user script for [mpv](https://wiki.archlinux.org/title/Mpv)
that offers utilities for creating and modifying Anki flashcards from movies and TV shows.
It allows you to select subtitle lines, create audio clips and images, and send them to Anki.
The script supports secondary subtitles, configurable media formats, and customizable keyboard bindings.
Mpvacious works best with [Goldendict-ng](https://xiaoyifang.github.io/goldendict-ng/) or [Rikaitan](https://rikaitan.ajatt.top/).
Watch a [📽️ video demonstration](https://ajatt.top/blog/vid/sentence_mining_with_mpvacious.mp4).

✨ Ajatt-Tools is looking for **[new contributors](#contributing)**!

## Requirements

You need to install some third-party programs before you install mpvacious.

<table>
<tr>
    <th><a href="https://www.gnu.org/gnu/about-gnu.html">GNU/Linux</a></th>
    <th><a href="https://www.gnu.org/proprietary/malware-microsoft.en.html">Windows 10+</a></th>
    <th><a href="https://www.gnu.org/proprietary/malware-apple.en.html">macOS</a></th>
    <th>Comments</th>
</tr>
<tr>
    <td><a href="https://wiki.archlinux.org/index.php/Mpv">mpv</a></td>
    <td><a href="https://sourceforge.net/projects/mpv-player-windows/files">mpv</a></td>
    <td><a href="https://mpv.io/installation/">mpv</a></td>
    <td>mpvacious is a user-script for mpv. Get mpv v0.41.0 or newer.</td>
</tr>
<tr>
    <td><a href="https://wiki.archlinux.org/index.php/Anki">Anki</a></td>
    <td colspan="2" align="center"><a href="https://apps.ankiweb.net/">Anki</a></td>
    <td></td>
</tr>
<tr>
    <td colspan="3" align="center"><a href="https://ankiweb.net/shared/info/2055492159">AnkiConnect</a></td>
    <td>Install from AnkiWeb.</td>
</tr>
<tr>
    <td><a href="https://www.archlinux.org/packages/core/x86_64/curl/">curl</a></td>
    <td colspan="2" align="center"><a href="https://curl.haxx.se/">curl</a></td>
    <td>Installed by default on all platforms except Windows 7.</td>
</tr>
<tr>
    <td><a href="https://www.archlinux.org/packages/extra/x86_64/xclip/">xclip</a> or <a href="https://archlinux.org/packages/extra/x86_64/wl-clipboard">wl-copy</a></td>
    <td></td>
    <td>pbcopy</td>
    <td>To copy subtitle text to clipboard.</td>
</tr>
</table>

Install all dependencies at once (on [Arch-based](https://www.parabola.nu/)
[distros](https://www.gnu.org/distros/free-distros.en.html)):

```
sudo pacman -Syu mpv curl xclip --needed
trizen -S anki
```

## Prerequisites

* A guide on how to set up Anki can be found [on our site](https://tatsumoto.neocities.org/blog/setting-up-anki.html).
* If you're on a [Windows](https://www.fsf.org/windows) or a [Windows-like](https://reactos.org/) machine,
  a mpv build by `shinchiro` is recommended.
* **macOS** users are advised to use [homebrew](https://brew.sh/) or manually add `mpv` to `PATH`.
* Note that it is not recommended to use FlatPak or similar containers.
  If you still want to, [read this](howto/flatpak.md).
* Make sure that your build of mpv supports encoding of audio and images.
  This shell command can be used to test it.

  ```
  $ mpv 'test_video.mkv' --loop-file=no --frames=1 -o='test_image.jpg'
  ```

  If the command fails, find a compatible build on the [mpv website](https://mpv.io/installation/)
  or instead install FFmpeg and [enable FFmpeg support](#configuration) in `mpvacious`'s config file.
* Most problems with adding audio or images to Anki cards can be fixed
  by installing FFmpeg and enabling it settings.

## Installation

There are multiple ways you can install `mpvacious`.

We recommend using GNU/Linux.
Windows is not recommended,
but we acknowledge that some people haven't switched to GNU/Linux yet.

### From the AUR

`mpvacious` can be installed with the [mpv-mpvacious](https://aur.archlinux.org/packages/mpv-mpvacious/) package.
This method will install mpvacious to `/etc/mpv`.

### Using Bash on GNU/Linux and macOS

*Requires `curl` and `unzip`.*

Run [install.sh](scripts/install.sh) with this command:

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Ajatt-Tools/mpvacious/HEAD/scripts/install.sh)"
```

On GNU/Linux, we try to detect what package manager variant of the config location you're using, with precedent being:

```
~/.var/app/io.mpv.Mpv     (flatpak)
~/snap/mpv
~/snap/mpv-wayland
~/.config/mpv
```

To install into any of these locations, make sure the ones above it don't exist.

### Using Powershell on Windows

Open [Powershell](https://learn.microsoft.com/en-us/powershell/).

*Optional, needed to run a remote script the first time if not enabled already:*

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
```

Run [install.ps1](scripts/install.ps1) with this command:

```powershell
irm https://raw.githubusercontent.com/Ajatt-Tools/mpvacious/HEAD/scripts/install.ps1 | iex
```

**NOTE**: If this command is run in an mpv installation directory with `portable_config`,
it'll install there instead of `AppData`.

### Development mode - Using git

Installing Mpvacious in development mode allows contributors to easily test their changes.
With this setup, any changes made to the *.lua files will be applied immediately after restarting mpv.

#### First approach

Clone the repository, then create a symlink from the `mpvacious` directory to the mpv config directory.

Commands for GNU/Linux:

```bash
git clone 'https://github.com/Ajatt-Tools/mpvacious.git'
mkdir -p ~/.config/mpv/scripts/
cd mpvacious
bash scripts/symlink.sh
```

To update an existing installation, use `git` in the project folder.

```bash
git pull
```

#### Second approach

Clone the repo directly into the `mpv/scripts` directory.

Commands for GNU/Linux:

```bash
mkdir -p ~/.config/mpv/scripts/
git clone 'https://github.com/Ajatt-Tools/mpvacious.git' ~/.config/mpv/scripts/mpvacious
```

To update an existing installation, use `git`.

```
cd ~/.config/mpv/scripts/mpvacious && git pull
```

### Manually

This way is not recommended because it's easy to make a mistake during the process
and end up with a broken installation.

`mpvacious` is a user-script for mpv,
so it has to be installed in the directory `mpv` reads its user-scripts from.
mpvacious requires mpv 0.41.0 or newer.

| OS                 | Location                                         |
|--------------------|--------------------------------------------------|
| GNU/Linux or macos | `~/.config/mpv/scripts/`                         |
| Windows            | `C:/Users/Username/AppData/Roaming/mpv/scripts/` |

Download
[the latest release](https://github.com/Ajatt-Tools/mpvacious/releases)
or [the master branch](https://github.com/Ajatt-Tools/mpvacious/archive/refs/heads/master.zip)
for a development version, and extract the "mpvacious" folder
to your [mpv scripts](https://github.com/mpv-player/mpv/wiki/User-Scripts) directory.

<details>

<summary>Expected directory tree</summary>

```
~/.config/mpv/scripts
|-- other script 1
|-- other script 2
|-- mpvacious
|   |-- main.lua
|   |-- helpers.lua
|   `-- other files
`-- other script 3
```

</details>

<details>

<summary>A note for Celluloid</summary>

In [Celluloid](https://www.archlinux.org/packages/community/x86_64/celluloid/)
user scripts are installed in `/.config/celluloid/scripts/`.
When following the instructions above, replace `.config/mpv` with `.config/celluloid`
and optionally `mpvacious` with the name of the folder mpvacious is cloned into.

</details>

## Configuration

The config file should be created by the user, if needed.

| OS                 | Config location                                                   |
|--------------------|-------------------------------------------------------------------|
| GNU/Linux          | `~/.config/mpv/script-opts/subs2srs.conf`                         |
| Windows            | `C:/Users/Username/AppData/Roaming/mpv/script-opts/subs2srs.conf` |
| Windows (portable) | `mpv.exe folder/portable_config/script-opts/subs2srs.conf`        |

If a parameter is not specified
in the config file, the default value will be used.
mpv doesn't tolerate spaces before and after `=`.

<p align="center">
  <a href="mpvacious/config/default_config.conf">Example configuration file</a>
</p>

If the first field is empty, it will be set contain the string `[empty]`.
Otherwise, Anki won't allow mpvacious to add new notes.
This won't happen if the sentence field is first in the note type settings.

**Tip**: Try [our official note type](https://ankiweb.net/shared/info/1557722832)
if you don't want to configure note fields yourself.
Alternatively, we have a collection of user-created note types, which you can browse
[here](https://github.com/Ajatt-Tools/AnkiNoteTypes).

If you are having problems playing media files on older mobile devices,
set `audio_format` to `mp3` and/or `snapshot_format` to `jpg`.
Otherwise, I recommend sticking with `opus` for audio,
and `avif` or `webp` for images,
as they greatly reduce the size of the generated files.

Forvo pronunciation downloads use MP3 sources or OGG sources
depending on the `audio_format` config option.
The configured Opus container does not change which source format is downloaded.
If Forvo data is unavailable or malformed,
mpvacious warns and skips the pronunciation without changing the generated note fields.

If you still use AnkiMobile (the [proprietary](https://www.gnu.org/proprietary/) Anki app),
set `opus_container` to `m4a` or `webm`. I'll allow iOS to play Opus files, while still maintaining
compatibility with non-Apple devices. For ancient iOS devices, set `opus_container` to
[`caf`](https://en.wikipedia.org/wiki/Core_Audio_Format). CAF plays only on Anki Desktop,
AnkiWeb in Safari and AnkiMobile, and is really not recommended. (Please note that
[Lockdown Mode](https://support.apple.com/en-us/105120) completely disables Opus and AVIF support,
though you may try to add an exception for AnkiMobile.)

If no matter what mpvacious fails to create audio clips and/or snapshots,
change `use_ffmpeg` to `yes`.
By using ffmpeg instead of the encoder built in mpv you can work around most encoder issues.
You need to have `ffmpeg` installed for this to work.

### Key bindings

The user may change some global key bindings, though this step is not necessary.
See [Usage](#usage) for the explanation of what they do.

| OS        | Config location                                    |
|-----------|----------------------------------------------------|
| GNU/Linux | `~/.config/mpv/input.conf`                         |
| Windows   | `C:/Users/Username/AppData/Roaming/mpv/input.conf` |

Default bindings:

```
a            script-binding mpvacious-menu-open

Ctrl+g       script-binding mpvacious-animated-snapshot-toggle

Ctrl+n       script-binding mpvacious-export-note

Ctrl+b       script-binding mpvacious-update-selected-note
Ctrl+B       script-binding mpvacious-overwrite-selected-note

Ctrl+m       script-binding mpvacious-update-last-note
Ctrl+M       script-binding mpvacious-overwrite-last-note

g            script-binding mpvacious-quick-card-menu-open
Alt+g        script-binding mpvacious-quick-card-sel-menu-open

Ctrl+c       script-binding mpvacious-copy-primary-sub-to-clipboard
Ctrl+C       script-binding mpvacious-copy-secondary-sub-to-clipboard
Ctrl+t       script-binding mpvacious-autocopy-toggle

H            script-binding mpvacious-sub-seek-back
L            script-binding mpvacious-sub-seek-forward

Alt+h        script-binding mpvacious-sub-seek-back-pause
Alt+l        script-binding mpvacious-sub-seek-forward-pause

Ctrl+h       script-binding mpvacious-sub-rewind
Ctrl+H       script-binding mpvacious-sub-replay
Ctrl+L       script-binding mpvacious-sub-play-up-to-next

Ctrl+v       script-binding mpvacious-secondary-sid-toggle
Ctrl+k       script-binding mpvacious-secondary-sid-prev
Ctrl+j       script-binding mpvacious-secondary-sid-next
```

**Note:** A capital letter means that you need to press Shift in order to activate the corresponding binding.
For example, <kbd>Ctrl+M</kbd> actually means <kbd>Ctrl+Shift+m</kbd>.
`mpv` accepts both variants in `input.conf`.

## Usage

* [Create a card](howto/create_card.md)
* [Quick card creation](howto/create_quick_card.md)
* [Updating selected cards](howto/update_selected_card.md)
* [Open the "Add" dialog](howto/add_dialog.md)
* [Usage with Rikaitan](howto/yomichan.md)
* [Usage with GoldenDict](howto/goldendict.md)

### Global bindings

**Menu:**

* <kbd>a</kbd> - Open `advanced menu`.

**Enable\Disable animation:**

* <kbd>Ctrl+g</kbd> - If animation is enabled, animated snapshots will be generated instead of static images.
  Animated snapshot are like GIFs (just in a different format)
  and will capture the video from the start to the end times selected.
  Attached cover art, such as an audiobook cover, always uses static image settings even when animation is enabled.

**Make a card:**

* <kbd>Ctrl+n</kbd> - Export a card with the currently visible subtitle line on the front.
Use this when your subs are well-timed,
and the target sentence doesn't span multiple subs.

**Quick card creation:**

* <kbd>g</kbd> - Quick card creation menu.
* <kbd>Alt+g</kbd> - Quick card creation, card selection menu.

**Update the selected cards:**

* <kbd>Ctrl+b</kbd> - Append to the media fields of the selected Anki cards.
* <kbd>Ctrl+Shift+b</kbd> - Overwrite media fields of the selected Anki cards.

**Update the last card:**

* <kbd>Ctrl+m</kbd> - Append to the media fields of the newly added Anki card.
* <kbd>Ctrl+Shift+m</kbd> - Overwrite media fields of the newly added Anki card.

When updating [targeted-sentence cards](https://ajatt.top/blog/discussing-various-card-templates.html#targeted-sentence-cards),
mpvacious preserves highlighting around the first exact occurrence of the stored target in the new sentence.

If the configured note type cannot be found or its first field cannot be read,
new-note export stops before creating media and retains your subtitle selection for a retry.

When updating recent notes,
mpvacious compares the configured sentence field with the current subtitle.
If a target sentence does not appear related, select **Yes** to update anyway or **No** to cancel.
The prompt defaults to "No" and displays its timeout.
Changing the loaded video cancels an unanswered update confirmation and clears
saved subtitle timings and quick-creation options.
Selecting **No** preserves your selection and quick-creation options.
If media creation fails during an update, the existing note fields are left unchanged.

**Clipboard:**

* <kbd>Ctrl+c</kbd> - Copy current subtitle string to the system clipboard.
* <kbd>Ctrl+t</kbd> - Toggle automatic copying of subtitles to the clipboard.

**Seeking:**

* <kbd>Shift+h</kbd> and <kbd>Shift+l</kbd> - Seek to the previous or the next subtitle.
* <kbd>Alt+h</kbd> and <kbd>Alt+l</kbd> - Seek to the previous, or the next subtitle, and pause.
* <kbd>Ctrl+h</kbd> - Seek to the start of the currently visible subtitle. Use it if you missed something.
* <kbd>Ctrl+Shift+h</kbd> - Replay current subtitle line, and pause.
* <kbd>Ctrl+Shift+l</kbd> - Play until the end of the next subtitle, and pause. Useful for beginners who need
  to look up words in each and every dialogue line.
  If pressed during replay, playback continues past the current subtitle and pauses at the next one's end.

**Secondary subtitles:**

* <kbd>Ctrl+v</kbd> - Toggle visibility.
* <kbd>Ctrl+k</kbd> - Switch to the previous subtitle if it's not already selected.
* <kbd>Ctrl+j</kbd> - Switch to the next subtitle if it's not already selected.

### Menu options

Advanced menu has the following options:

* <kbd>i</kbd> - Cycle between display modes.
* <kbd>v</kbd> - Open subtitle selection menu. Upon exit, this menu exports selected subtitles into Advanced menu.

* <kbd>f</kbd> - Increment number of cards to update.
  Only affects note updating, including quick card creation.
  The number of cards to update is reset to 1 upon updating a note.
* <kbd>shift+f</kbd> - Decrement number of cards to update.

* <kbd>c</kbd> - Interactive subtitle selection.
  The range of the currently displayed subtitle line is selected. The selection then grows both ways based on the following displayed lines.
  It does nothing if there are no subs on screen.

* <kbd>shift+s</kbd> - Set the start time to the current sub.
  The selection then grows forward based on the following displayed lines.
  The default selection spans across the range of the currently displayed subtitle line.
* <kbd>shift+e</kbd> - Set the end time to the current sub.
  The selection then grows backward based on the following displayed lines.
  The default selection spans across the range of the currently displayed subtitle line.

Then seek with <kbd>Shift+h</kbd> and <kbd>Shift+l</kbd> to the previous/next line that you want to add.
Press <kbd>n</kbd> to make the card.

* <kbd>r</kbd> - Forget all previously saved timings and associated dialogs.

* <kbd>z</kbd> and <kbd>Shift+z</kbd> - Adjust subtitle delay.

If above fails, you have to manually set timings.

* <kbd>s</kbd> - Set the start time.
  The selection then grows forward based on the following displayed lines.
  The default selection spans across the selected start point and the end of the subtitle line.
* <kbd>e</kbd> - Set the end time.
  The selection then grows backward based on the following displayed lines.
  The default selection spans across the selected end point and the start of the subtitle line.

Then, as earlier, press <kbd>n</kbd> to make the card.

Alternatively:

* <kbd>m</kbd> to update the last card(s). (<kbd>Shift+m</kbd> to overwrite)
* <kbd>b</kbd> to update the selected card(s). (<kbd>Shift+b</kbd> to overwrite)

**Tip**: change playback speed by pressing <kbd>[</kbd> and <kbd>]</kbd>
to precisely mark start and end of the phrase.

### New Note Timer

The **new note timer** feature allows mpvacious to automatically detect and update new Anki notes
without manual intervention. When enabled, mpvacious will periodically check for new notes
and automatically add media (audio and images) to them if they match your configured note type.

To enable this feature, set `enable_new_note_timer=yes`,
and assign `model_name` and `deck_name`
in your [config file](mpvacious/config/default_config.conf).
You can adjust how often mpvacious checks for new notes with the `new_note_timer_interval_seconds` setting.

When this feature is enabled, you no longer need to manually press "m" to update notes
that were created externally (e.g., with GoldenDict or Rikaitan). The process happens automatically
in the background.

### My subtitles are not in sync

If subs are badly timed, first, you can shift timings
using key bindings provided by mpv (usually <kbd>z</kbd> and <kbd>Shift+z</kbd>).

Alternatively, try to re-time subtitles.
Read [Retiming subtitles](https://tatsumoto.neocities.org/blog/retiming-subtitles) for details.

### Example sentence card

With mpvacious you can make cards like this in just a few seconds.

![card-example](https://user-images.githubusercontent.com/69171671/92900057-e102d480-f40e-11ea-8cfc-b00848ca66ff.png)

### Audio cards

It is possible to make a card with just audio, and a picture
when subtitles for the show you are watching aren't available, for example.
mpv by default allows you to do a `1` second exact seek by pressing <kbd>Shift+LEFT</kbd> and <kbd>Shift+RIGHT</kbd>.
Open the mpvacious menu by pressing <kbd>a</kbd>, seek to the position you need, and set the timings.
Then press <kbd>g</kbd> to invoke the `Add Cards` dialog.
Here's a [video demonstration](https://redirect.invidious.io/watch?v=BXhyckdHPGE).

If the show is hard-subbed, you can use
[transformers-ocr](https://tatsumoto.neocities.org/blog/mining-from-manga.html)
to recognize and add text to the card.

### Secondary subtitles

If you want to add a translation to your cards, and you have the subtitles in that language,
you can add them as secondary subtitles if you run `mpv` with `--secondary-sid=<sid>` parameter,
`sid` being the track identifier for the subtitle.

You also need to specify `secondary_field` in the [config file](#Configuration)
if it is different from the default.

If you want to load secondary subtitles **automatically**, don't modify the run parameters
and instead set the desired languages in the config file (`secondary_sub_lang` option).

Secondary subtitles will be visible when hovering over the top part of the `mpv` window.

https://user-images.githubusercontent.com/69171671/188492261-909ba3e8-b82c-493f-88cf-0ec953dfcfe1.mp4

By pressing <kbd>Ctrl</kbd>+<kbd>v</kbd> you can control secondary sid visibility without using the mouse.

### Other tools

If you don't like the default *Rikaitan Search* tool, try:

* [GoldenDict](howto/goldendict.md)
* Clipboard Inserter browser add-on
([chrome](https://chrome.google.com/webstore/detail/clipboard-inserter/deahejllghicakhplliloeheabddjajm))
([firefox](https://addons.mozilla.org/ja/firefox/addon/clipboard-inserter/))
* An HTML page ([1](https://pastebin.com/zDY6s3NK)) ([2](https://pastebin.com/hZ4sawL4))
to paste the contents of your clipboard to

You can use any HTML page as long as it has \<body\>\</body\> in it.

### Additional mpv key bindings

I recommend adding these lines to your [input.conf](#key-bindings) for smoother experience.

```
# vim-like seeking
l seek 5
h seek -5
j seek -60
k seek 60

# Cycle between subtitle files
K cycle sub
J cycle sub down

# Add/subtract 50 ms delay from subs
Z add sub-delay +0.05
z add sub-delay -0.05

# Adjust timing to previous/next subtitle
X sub-step 1
x sub-step -1
```

For example, check out [my input.conf file](https://github.com/tatsumoto-ren/dotfiles/blob/main/.config/mpv/input.conf).

## Profiles

Mpvacious supports config profiles.
To make use of them, create a new config file called `subs2srs_profiles.conf`
in the same folder as your [subs2srs.conf](#Configuration).
Inside the file, define available profile names (without `.conf`) and the name of the active profile:

```
profiles=subs2srs,english,german
active=subs2srs
```

In the example above, I have three profiles.
The first one is the default,
the second one is for learning English,
the third one is for learning German.

Then in the same folder create config files for each of the defined profiles.
For example, below is the contents of my `english.conf` file:

```
deck_name=English sentence mining
model_name=General
sentence_field=Question
audio_field=Audio
image_field=Extra
```

You don't have to redefine all settings in the new profile.
Specify only the ones you want to be different from the default.

To cycle profiles, open the advanced menu by pressing <kbd>a</kbd> and then press <kbd>p</kbd>.
At any time you can see what profile is active in the menu's status bar.

After the first media file loads, another mpv script can select a profile by name.
The example below assumes the `english` profile's destination deck already exists in Anki.
With `create_deck=yes`, mpvacious requests deck creation but does not wait for Anki before the next command.

```lua
mp.commandv("script-message", "subs2srs-set-profile", "english")
mp.commandv("script-binding", "mpvacious-export-note")
```

Use a name from `subs2srs_profiles.conf` without `.conf`, or use `subs2srs` to return to the base settings.
You can select `subs2srs` even if it is not listed. If the requested profile is selectable and already active,
mpvacious does nothing. Any other unlisted name produces a warning, even if it is the active name.
The profile stays unchanged, so a subsequent export still uses the same deck and note type.
If you omit the name or pass an empty string, mpvacious shows the command usage and keeps the current profile.

## Contributing

Since Ajatt-Tools is a distributed effort, we **highly welcome new contributors**!

Install the project in development mode to easily test and commit your changes.

Try these libre code editors with [lua](https://wiki.archlinux.org/title/Lua) support:

- [pycharm-community-edition](https://archlinux.org/packages/?name=pycharm-community-edition) with [emmylua](https://github.com/EmmyLua/Intellij-EmmyLua2)
- [vscodium](https://aur.archlinux.org/packages/vscodium) with [sumneko.lua](https://open-vsx.org/extension/sumneko/lua)

Make sure to use an automatic code formatter.
Also see: [Running tests](#running-tests).

### Lua formatting

Install [StyLua](https://github.com/JohnnyMorganz/StyLua)
from Arch Linux's [official repositories](https://archlinux.org/packages/?name=stylua):

```bash
sudo pacman -S stylua
```

Before committing, run `make format` to format code.
Use `make format-check` to check without modifying files.

### Running tests

From the repository root, run:

```bash
make test
```

This uses GNU Make and Bash to run the suites under Lua, LuaJIT, and headless mpv.
The runner links this checkout into a temporary mpv config directory, so no development installation is needed.
The mpv run must report `[mpvacious] TESTS PASSED` and exit successfully.

### Issues and pull requests

Do not create issues or pull requests
until you've discussed your intentions with us first in the
[chat](https://ajatt.top/blog/join-our-community.html).

You may open an issue after we've discussed it and agreed that it would be worth submitting one.

Before starting a new PR,
reach out in the chat and explain what you want to accomplish
so you don't spend time writing code that won't be accepted.

## Custom Subtitle Filtering

While the default subtitle processing in `mpvacious` is sufficient for most users, you can define custom logic to handle specific needs, such as filtering bilingual subtitles.

### Setup

To use this feature, create the following directory and an **empty `main.lua**` file (required to prevent `mpv` from reporting a plugin error):

| OS                 | Plugin Location                                                                   |
| ------------------ | --------------------------------------------------------------------------------- |
| GNU/Linux          | `~/.config/mpv/scripts/mpvacious_custom_subtitle_filter/`                         |
| Windows            | `C:/Users/Username/AppData/Roaming/mpv/scripts/mpvacious_custom_subtitle_filter/` |
| Windows (portable) | `mpv.exe folder/portable_config/scripts/mpvacious_custom_subtitle_filter/`        |

**Structure:**

```text
mpvacious_custom_subtitle_filter/
├── main.lua                   # Empty file to satisfy mpv
└── custom_subtitle_filter.lua # Your custom logic
```

### How it Works

`mpvacious` will automatically load `custom_subtitle_filter.lua` and look for these exported functions:

* **`preprocess(text)`**: The primary function for filtering or reformatting raw subtitles.
* **`trim(text)`**: Overrides the internal trimmer. Note that internal trimming must be enabled via `clipboard_trim_enabled=yes` in `subs2srs.conf`.
* **`init(config)`**: Called on load to setup keybindings or initialize custom logic. It receives a **configuration table** containing:
  * **`get_mode`**: A **getter function** that returns the current `custom_subtitle_filter_mode`, ensuring your script stay in sync with profile switches.

### Configuration

You can control the filter's behavior via `subs2srs.conf` and its profiles:

* **`custom_subtitle_filter_mode`**: A string accessible via `config.get_mode()` in `init`. Use this to dynamically toggle or change filtering logic when switching profiles—for example, set it to `japanese` in your JP profile and `none` in others.

### Using the Example Script

An [example script](./.github/RELEASE/custom_subtitle_filter_example.lua) is available within the repository.

This script is designed to extract Japanese lines from bilingual subtitles. While originally tailored for **Japanese/Chinese** pairs, it works for any language combined with Japanese because it identifies lines based on the presence of **Kana**.

To use it, copy the example's logic into your `custom_subtitle_filter.lua` and modify it to suit your workflow.

## Hacking

If you want to modify this script
or make an entirely new one from scratch,
these links may help.

* https://mpv.io/manual/master/#lua-scripting
* https://github.com/mpv-player/mpv/blob/master/player/lua/defaults.lua
* https://github.com/erjiang/subs2srs
