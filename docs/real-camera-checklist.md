<!-- SPDX-License-Identifier: MIT -->
# Real-camera checklist

Things the automated tests and the simulated camera can't check. Go through
them with a real OBSBOT Tiny 2 before a release; about an hour. Note anything
that's off and send it with **Help › Report a problem** (it adds the details
Gimbot needs, including how the preview gets its video).

Tick each box as you go. "OK" means it does what the line says.

## 1. Picture and aiming

- [ ] Double-click the middle of the picture: the camera turns so that spot is in the middle.
- [ ] Double-click near each corner: same, without overshooting much.
- [ ] Zoom in to 2×, then double-click: still lands close to the spot.
- [ ] Drag on the picture: the camera steers the way you drag, at the same speed however far you drag; let go and it stops.
- [ ] The dial: a short push and a push to the edge turn the camera at the same speed. It reacts as soon as you move the knob.
- [ ] Hold Shift while using the dial, dragging or the arrow keys: a quarter of the speed. Let go of Shift mid-move: back to full.
- [ ] Zoom in to 4×, then steer: the picture moves across the screen at about the same pace as zoomed out.
- [ ] Scroll on the picture: zooms in and out.
- [ ] **Lock** (or Ctrl+Shift+A): double-click, drag and scroll on the picture do nothing and a short reminder shows. The aim pad and the arrow keys still move the camera.
- [ ] Unlock: all three work again.
- [ ] The Lock button, its "Aiming locked" look and the reminder are easy to read over a bright picture (point the camera at a window).

## 2. Speeds

- [ ] Settings › Camera › Movement and zoom › **Check the speeds**: the camera turns to one side and across for about 10 seconds and Gimbot says whether its speeds match. Write down what it says.
- [ ] Check the speeds again and press **Stop**, then once more and press an arrow key: the check ends at once and the camera does as told.
- [ ] **Steering speed** at 30°/s, straight ahead, dial held at the right edge until the camera stops: about 4 seconds.
- [ ] Steering speed at its maximum (90°/s): hold an arrow key from one side to the other and time it. It should be close to the "edge to edge" time shown.
- [ ] Hold up and right together: the camera moves diagonally, not mostly sideways.
- [ ] Steering speed at its minimum: noticeably slow, still smooth.
- [ ] Steering speed at its minimum, zoomed to 4×, with Shift, up and right together: the camera creeps diagonally (not only sideways) and Speed shows a decimal, not 0. If it doesn't move at all, note the slowest Speed that does.
- [ ] **Preset speed**: Fast, Normal, Smooth and Cinematic each take about as long as the menu says, for a preset across the room.
- [ ] While steering, the live Speed readout shows a sensible number and goes back to 0 when you stop.

## 3. Preview frame rates (new in 0.1.0-beta.21)

Open the quality menu (top right of the picture). Each size has its frame rates
as small buttons. After each choice, open **Help › About Gimbot**: the line
"Preview video" says how the picture is coming in.

- [ ] **1080p · 60**: picture appears. About says "Qt, 1080p 60 fps".
- [ ] **1080p · 30**: picture appears within a couple of seconds. About says "direct, 1080p 30 fps MJPEG". Motion looks like 30 fps (a bit less fluid than 60).
- [ ] 1080p · 25, 24, 20, 15: each appears.
- [ ] **4K · 15**: appears; the computer stays responsive.
- [ ] **720p · 30** and **640×360 · 15** (the small raw format): appear.
- [ ] CPU use (System Monitor, Gimbot's own line), a minute each: preview at Auto, 1080p · 60, 1080p · 30, preview off, and hidden to the tray. Write all five down; off and hidden should be close to 0.
- [ ] Back to **Auto**: picture returns at the usual size.
- [ ] At 1080p · 30, unplug the camera: Gimbot says it's looking for the camera. Plug it back in: the picture comes back.
- [ ] Start OBS (or another app) on the camera, then choose 1080p · 30 in Gimbot: Gimbot says "OBS Studio is using the camera" and how to use OBS's Virtual Camera. No freeze, no crash.
- [ ] Click **Free for calls** on the picture, then start a Google Meet or Zoom call: the call gets the picture. Gimbot's tracking and aiming still work.
- [ ] Tray menu › **Free the camera for calls and other apps**: same, and unticking it brings the preview back.
- [ ] With the preview showing, put the computer to sleep and wake it: the preview comes back by itself within a few seconds.
- [ ] Settings › Gimbot › **Lower preview frame rates** off: the menu shows only each size's top rate. Back on: the other rates return.
- [ ] Hide the window to the tray at 1080p · 30 and bring it back: the picture resumes.

## 4. Notices and the picture

- [ ] Point the camera at a window or a lamp: the notices on the picture (Mirror, Paused, Tracking area…) and the "Follow" buttons are readable.
- [ ] **Off** in the Follow row turns tracking off; choosing a mode turns it back on.
- [ ] The outline that flashes when you use an "also on the Studio page" link in Settings is visible over a bright picture.
- [ ] Move the camera while tracking: the "paused" notice appears (the longer one the first time), the Follow row keeps the mode marked, and Resume works.
- [ ] Save a preset as **Follow me** and turn tracking off. Go to it: the camera gets there first, and only then starts tracking.
- [ ] Save another as **Stay put** and go to it while tracking: tracking turns off, the camera holds still, and the picture says "staying put". **Follow me** there starts tracking.
- [ ] Change a preset with its ⋯ menu: its label changes, and so does what it does. It's remembered after a restart.
- [ ] Both kinds with the preview off (Free for calls): they work the same, and the notice still shows.
- [ ] Move the camera by hand on the way to a Follow me preset: it stops there and tracking is paused, with Resume.

## 5. Status light, sleep and microphone

- [ ] Settings › Gimbot › About this camera › **Status light**: shows the level the camera's light is really at (the SDK can only read it; change it in OBSBOT Center and check Gimbot follows).
- [ ] Put the camera to sleep: it turns down and the picture shows the chosen sleep picture.
- [ ] Settings › Sleep › **Picture on the camera while asleep**: each of the three pictures shows on the camera while asleep.
- [ ] **Keep the microphone on while asleep**: on, another app still hears you while asleep; off, it doesn't.
- [ ] The sleep timer in the top bar set to 5 minutes puts the camera to sleep after 5 minutes without use.

## 6. First run and the Studio page

To see the first run again, quit Gimbot and move `~/.config/gimbot/gimbot.conf`
somewhere else (put it back afterwards to keep your settings).

- [ ] The first run asks "What will you mostly use it for?". Each answer sets tracking to Person with the style it describes.
- [ ] Next to the picture, "You're set up" lists what to do next. **Save this view** opens the name box and the preset appears.
- [ ] On a fresh start, the Aim and Image cards are folded to one line each, with a summary that matches the camera. A click opens them, and they stay open after a restart.
- [ ] Every control in the Image card changes the picture as you move it (brightness, white balance, focus, exposure, HDR, mirror, contrast, saturation, hue, anti-flicker, sharpness).
- [ ] Follow in the Tracking card and the Follow row on the picture always show the same mode, whichever you use.
- [ ] Settings shows four groups (Camera, Tracking, Sleep, Gimbot) with their sections under them; clicking each goes to the right place.

## 7. Presets

- [ ] Save, go to, rename, update, reorder (drag) and delete a preset.
- [ ] Ctrl+1–3 goes to a preset; on the empty place marked with the shortcut, it opens "Save this view".
- [ ] **Start here** on a preset: it gets the Start badge. Turn the camera off and on (unplug, replug): it starts at that preset.
- [ ] Settings › Camera › When it turns on › **Reset**: the Start badge goes; the camera starts straight ahead.

## 8. The tray remote (new in 0.1.0-beta.26)

- [ ] Click the tray icon: the small remote opens beside the tray, at its full height. Write down where it opens if it's somewhere else.
- [ ] It closes with Esc, with ×, by clicking the icon again, and by clicking another window.
- [ ] During a call (Google Meet) with Gimbot's window closed: presets, the dial, zoom and Sleep work, and the call keeps its picture.
- [ ] The number keys 1–3 go to the presets and the arrow keys steer while the remote is open.
- [ ] Right-click the icon: the menu is the same as before.
- [ ] With a second screen: the remote opens on the screen with the tray.
- [ ] Settings › App and updates › **Tray icon opens the small remote** off: a click opens the window again.

## Results

Version tested: ______  Date: ______  Qt version (Help › About): ______

Check the speeds said: ______________________

Anything that didn't work, and what you saw:
