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

// For the camera's frames, with one copy: copies n bytes of an MJPEG frame
// into out (reusing its memory), putting the standard tables in on the way
// if they're missing; then decodePrepared() decodes it without copying.
void copyWithTables(const char *data, qsizetype n, QByteArray &out);
QImage decodePrepared(const QByteArray &jpeg, int scale = 1);

// The size a prepared frame decodes to at scale (invalid if unreadable).
QSize preparedSize(const QByteArray &jpeg, int scale = 1);
// Decodes a prepared frame straight into dst (Format_RGB32 rows of
// bytesPerLine, size from preparedSize), so it needn't be copied again.
// False if the frame is damaged. inPlace says whether it really was
// written straight in (rather than decoded elsewhere and copied over).
bool decodeInto(const QByteArray &jpeg, int scale, uchar *dst, int bytesPerLine, QSize size, bool *inPlace = nullptr);

// A YUYV frame has two bytes per pixel; anything shorter was cut off.
bool yuyvLooksComplete(qsizetype bytes, int width, int height);

} // namespace framedecode
