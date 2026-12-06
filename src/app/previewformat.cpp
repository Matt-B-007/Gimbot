// SPDX-License-Identifier: MIT
#include "previewformat.hpp"

#include <algorithm>
#include <cstdlib>
#include <functional>

namespace preview {

int choose(const std::vector<Format> &formats, int targetHeight, int quality)
{
    if (formats.empty()) return -1;
    // Smooth frame rates first; fall back to whatever there is.
    std::vector<int> pool;
    for (int i = 0; i < int(formats.size()); ++i)
        if (formats[i].maxFps >= 29.5f && formats[i].height > 0) pool.push_back(i);
    if (pool.empty())
        for (int i = 0; i < int(formats.size()); ++i) pool.push_back(i);

    int want = 0;
    switch (quality) {
    case 1: want = 720; break;
    case 2: want = 1080; break;
    case 3: want = 2160; break;
    // Auto: enough for the window, between 720p and 1080p. 4K at 30 fps
    // looks no better in a window than 1080p at 60, and costs a lot more CPU
    // to decode, so it's only used when chosen.
    default: want = std::clamp(targetHeight, 720, 1080); break;
    }

    auto better = [&](int a, int b) { // is format a a better pick than b?
        const Format &fa = formats[a], &fb = formats[b];
        if (quality == 0) {
            // The smallest resolution that still covers the target; if none
            // does, the largest available.
            const bool ca = fa.height >= want, cb = fb.height >= want;
            if (ca != cb) return ca;
            if (fa.height != fb.height) return ca ? fa.height < fb.height : fa.height > fb.height;
        } else {
            const int da = std::abs(fa.height - want), db = std::abs(fb.height - want);
            if (da != db) return da < db;
            if (fa.height != fb.height) return fa.height > fb.height; // equal distance: sharper
        }
        if (fa.width != fb.width) return fa.width > fb.width;
        if (fa.maxFps != fb.maxFps) return fa.maxFps > fb.maxFps;
        return !fa.compressed && fb.compressed;
    };
    int best = pool.front();
    for (int i : pool)
        if (better(i, best)) best = i;
    return best;
}

std::vector<Choice> choices(const std::vector<Format> &formats)
{
    std::vector<Choice> out;
    for (int i = 0; i < int(formats.size()); ++i) {
        const Format &f = formats[size_t(i)];
        const int fps = int(f.maxFps + 0.5f);
        if (f.width <= 0 || f.height <= 0 || fps < 15) continue;
        auto it = std::find_if(out.begin(), out.end(), [&](const Choice &c) {
            return c.width == f.width && c.height == f.height && c.fps == fps;
        });
        if (it == out.end()) {
            out.push_back({f.width, f.height, fps, i});
        } else if (formats[size_t(it->format)].compressed && !f.compressed) {
            it->format = i; // same picture without decoding
        }
    }
    for (auto &c : out) c.shape = shapeOf(c.width, c.height);
    std::sort(out.begin(), out.end(), [](const Choice &a, const Choice &b) {
        if (a.shape != b.shape) return a.shape < b.shape;
        if (a.height != b.height) return a.height > b.height;
        if (a.width != b.width) return a.width > b.width;
        return a.fps > b.fps;
    });
    // Advice for the widescreen sizes, the ones most people want: the
    // sharpest, the smoothest (fastest frame rate, then the biggest), the
    // lightest on the computer, and "lighter" for what's in between.
    std::vector<Choice *> wide;
    for (auto &c : out)
        if (c.shape == Shape::Wide) wide.push_back(&c);
    if (wide.size() >= 2) {
        Choice *smooth = wide.front();
        for (auto *c : wide)
            if (c->fps > smooth->fps) smooth = c; // sorted biggest first, so the first fastest is the biggest
        wide.front()->note = Note::Sharpest;
        if (smooth != wide.front()) smooth->note = Note::Smoothest;
        if (wide.back()->note == Note::None) wide.back()->note = Note::Lightest;
        bool pastSmooth = false;
        for (auto *c : wide) {
            if (c == smooth)
                pastSmooth = true;
            else if (pastSmooth && c->note == Note::None)
                c->note = Note::Lighter;
        }
    }
    return out;
}

Shape shapeOf(int width, int height)
{
    if (width <= 0 || height <= 0) return Shape::Other;
    // Within a pixel or two: some cameras round odd sizes like 854x480.
    if (std::abs(width * 9 - height * 16) <= 16) return Shape::Wide;
    if (std::abs(width * 3 - height * 4) <= 8) return Shape::Classic;
    return Shape::Other;
}

std::vector<Format> tiny2Formats()
{
    return {{1920, 1080, 60, true}, {3840, 2160, 30, true}, {1280, 720, 60, true}, {1280, 960, 60, true},
            {1920, 1440, 60, true}, {640, 360, 30, false},  {640, 480, 25, false}};
}

std::vector<Row> rows(const std::vector<Format> &formats, const std::vector<SizeRates> &listed)
{
    std::vector<Row> out;
    for (const auto &c : choices(formats)) { // fastest first within a size, so the first is the top
        auto it = std::find_if(out.begin(), out.end(),
                               [&](const Row &r) { return r.width == c.width && r.height == c.height; });
        if (it == out.end())
            out.push_back({c.width, c.height, c.shape, c.note, c.fps, {c.fps}});
        else
            it->rates.push_back(c.fps);
    }
    for (auto &r : out) {
        for (const auto &l : listed)
            if (l.width == r.width && l.height == r.height)
                for (int fps : l.rates)
                    if (fps >= 15) r.rates.push_back(fps);
        std::sort(r.rates.begin(), r.rates.end(), std::greater<int>());
        r.rates.erase(std::unique(r.rates.begin(), r.rates.end()), r.rates.end());
    }
    return out;
}

std::vector<SizeRates> tiny2Rates()
{
    const std::vector<int> upTo60 = {60, 30, 25, 24, 20, 15}, upTo30 = {30, 25, 24, 20, 15};
    return {{1920, 1080, upTo60}, {3840, 2160, upTo30}, {1280, 720, upTo60},         {1280, 960, upTo60},
            {1920, 1440, upTo60}, {640, 360, upTo30},   {640, 480, {25, 24, 20, 15}}};
}

int find(const std::vector<Format> &formats, int width, int height, int fps)
{
    for (const auto &c : choices(formats))
        if (c.width == width && c.height == height && c.fps == fps) return c.format;
    return -1;
}

} // namespace preview
