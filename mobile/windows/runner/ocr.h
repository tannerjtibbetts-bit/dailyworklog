#ifndef RUNNER_OCR_H_
#define RUNNER_OCR_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <memory>

// Reads the text in a picture with the reader built into Windows (Windows.Media.Ocr), for the
// "dailyworklog/ocr" channel (lib/services/desktop_ocr.dart). The reading runs on its own thread;
// the answer comes back to the window as kOcrDoneMessage, which must be passed to OcrDone().
class Ocr {
 public:
  static constexpr UINT kOcrDoneMessage = WM_APP + 0x4F;

  Ocr(flutter::BinaryMessenger* messenger, HWND window);
  ~Ocr();

  // Call from the window's message handler for kOcrDoneMessage.
  static void OcrDone(LPARAM lparam);

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  HWND window_;
};

#endif  // RUNNER_OCR_H_
