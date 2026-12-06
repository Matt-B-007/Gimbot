// SPDX-License-Identifier: MIT
// Turns the camera's raw frames into pictures, for the preview when Gimbot
// reads the video itself (see directvideo.hpp). Kept apart so it can be
// tested without a camera.
#pragma once

#include <QByteArray>
#include <QImage>

namespace framedecode {

// An MJPEG frame with the standard Huffman tables put in if the camera left
// them out (many do); otherwise unchanged.
QByteArray withHuffmanTables(const QByteArray &jpeg);

// How much to shrink while decoding (1, 2, 4 or 8) so a big frame isn't
// decoded at full size for a small window: the largest that still leaves at
// least targetHeight pixels.
int scaleFor(int frameHeight, int targetHeight);

// Decodes an MJPEG frame, shrunk by scale, as Format_RGB32. Null if the
// frame is damaged (a camera sometimes sends a cut-off frame: skip it).
QImage decodeJpeg(const QByteArray &frame, int scale = 1);

// A YUYV frame has two bytes per pixel; anything shorter was cut off.
bool yuyvLooksComplete(qsizetype bytes, int width, int height);

} // namespace framedecode
