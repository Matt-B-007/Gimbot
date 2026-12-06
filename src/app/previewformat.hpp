// SPDX-License-Identifier: MIT
// Picks the video format for Gimbot's own preview.
//
// The camera offers many resolution and frame-rate combinations. Without a
// choice Qt takes its default, which is often small or slow, so the preview
// looks soft. This picks the sharpest one worth showing at the preview's
// size on screen, at a smooth frame rate. It only affects Gimbot's preview;
// other apps choose their own.
#pragma once

#include <vector>

namespace preview {

struct Format {
    int width = 0, height = 0;
    float maxFps = 0;
    bool compressed = false; // MJPEG: must be decoded, so raw wins a tie
};

// quality: 0 = auto (enough for targetHeight pixels on screen, 720p..1080p,
// preferring the smoother frame rate), 1 = 720p, 2 = 1080p, 3 = 4K. Returns an index into formats, or -1 if it is empty.
int choose(const std::vector<Format> &formats, int targetHeight, int quality);

// The menu's groups, in the order shown.
enum class Shape : int { Wide = 0, Classic = 1, Other = 2 }; // 16:9, 4:3, anything else

// A word of advice beside a widescreen size.
enum class Note : int { None = 0, Sharpest, Smoothest, Lighter, Lightest };

// One entry in the preview quality menu: a resolution and frame rate the
// camera really offers. Several formats (raw, MJPEG) can share one entry.
//
// Linux reports one frame-rate range per size, and Qt always runs a size at
// the top of its range, so through Qt each size appears once, at its fastest
// rate. rows() adds the other rates.
struct Choice {
    int width = 0, height = 0, fps = 0;
    int format = -1; // index of the best format for it (raw wins a tie)
    Shape shape = Shape::Other;
    Note note = Note::None;
};

Shape shapeOf(int width, int height);

// Every distinct resolution + frame rate, grouped 16:9, then 4:3, then
// anything else; sharpest first within a group, then fastest. Formats below
// 15 fps are left out (too choppy to be worth offering).
std::vector<Choice> choices(const std::vector<Format> &formats);

// Every frame rate the camera itself lists for a size (read directly from
// the device; Qt only reports the fastest).
struct SizeRates {
    int width = 0, height = 0;
    std::vector<int> rates;
};

// One row of the quality menu: a size, with its frame rates as small buttons.
// top is the rate Qt runs it at; the others need Gimbot to read the video
// itself (directvideo.hpp).
struct Row {
    int width = 0, height = 0;
    Shape shape = Shape::Other;
    Note note = Note::None;
    int top = 0;
    std::vector<int> rates; // fastest first, all >= 15 fps, always including top
};

// The menu rows: Qt's sizes in choices() order, each with every rate the
// camera lists for it. Without a list, each row has just its top rate.
std::vector<Row> rows(const std::vector<Format> &formats, const std::vector<SizeRates> &listed);

// The rates a Tiny 2 lists (from a real camera's v4l2-ctl --list-formats-ext).
std::vector<SizeRates> tiny2Rates();

// What a Tiny 2 offers through Qt, for the simulated camera's menu (taken from
// a real camera's v4l2-ctl --list-formats-ext: each size at its top rate).
std::vector<Format> tiny2Formats();

// The format for a menu entry, or -1 if this camera doesn't offer it.
int find(const std::vector<Format> &formats, int width, int height, int fps);

} // namespace preview
