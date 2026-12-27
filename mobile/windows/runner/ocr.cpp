#include "ocr.h"

#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.h>
#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <string>
#include <thread>
#include <variant>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;
using Result = flutter::MethodResult<EncodableValue>;

// A finished reading, carried from the reading thread back to the window's thread.
struct Done {
  std::unique_ptr<Result> result;
  bool ok = false;
  EncodableList lines;
  std::string error;
};

std::wstring Wide(const std::string& s) {
  if (s.empty()) return std::wstring();
  int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  std::wstring w(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()), w.data(), n);
  return w;
}

std::string Utf8(const std::wstring& w) {
  if (w.empty()) return std::string();
  int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), nullptr, 0, nullptr, nullptr);
  std::string s(n, '\0');
  WideCharToMultiByte(CP_UTF8, 0, w.data(), static_cast<int>(w.size()), s.data(), n, nullptr, nullptr);
  return s;
}

// Reads the picture at |path| (runs on a worker thread).
void Read(std::wstring path, Done* done) {
  using namespace winrt;
  using namespace winrt::Windows::Graphics::Imaging;
  using namespace winrt::Windows::Media::Ocr;
  using namespace winrt::Windows::Storage;
  try {
    init_apartment(apartment_type::multi_threaded);
  } catch (...) {
    // already set up on this thread
  }
  try {
    std::replace(path.begin(), path.end(), L'/', L'\\');
    StorageFile file = StorageFile::GetFileFromPathAsync(path).get();
    auto stream = file.OpenAsync(FileAccessMode::Read).get();
    BitmapDecoder decoder = BitmapDecoder::CreateAsync(stream).get();
    SoftwareBitmap bitmap = decoder.GetSoftwareBitmapAsync().get();
    bitmap = SoftwareBitmap::Convert(bitmap, BitmapPixelFormat::Bgra8, BitmapAlphaMode::Premultiplied);
    OcrEngine engine = OcrEngine::TryCreateFromUserProfileLanguages();
    if (!engine) engine = OcrEngine::TryCreateFromLanguage(winrt::Windows::Globalization::Language(L"en-US"));
    if (!engine) {
      done->error = "no_reader";
    } else {
      OcrResult result = engine.RecognizeAsync(bitmap).get();
      for (const OcrLine& line : result.Lines()) {
        double l = 1e9, t = 1e9, r = -1e9, b = -1e9;
        for (const OcrWord& word : line.Words()) {
          auto box = word.BoundingRect();
          l = (std::min)(l, static_cast<double>(box.X));
          t = (std::min)(t, static_cast<double>(box.Y));
          r = (std::max)(r, static_cast<double>(box.X + box.Width));
          b = (std::max)(b, static_cast<double>(box.Y + box.Height));
        }
        if (r < l) continue;
        done->lines.push_back(EncodableValue(EncodableMap{
            {EncodableValue("text"), EncodableValue(Utf8(std::wstring(line.Text())))},
            {EncodableValue("l"), EncodableValue(l)},
            {EncodableValue("t"), EncodableValue(t)},
            {EncodableValue("r"), EncodableValue(r)},
            {EncodableValue("b"), EncodableValue(b)},
        }));
      }
      done->ok = true;
    }
  } catch (const winrt::hresult_error& e) {
    done->error = Utf8(std::wstring(e.message()));
  } catch (...) {
    done->error = "failed";
  }
  try {
    uninit_apartment();
  } catch (...) {
  }
}

}  // namespace

Ocr::Ocr(flutter::BinaryMessenger* messenger, HWND window) : window_(window) {
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "dailyworklog/ocr", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const flutter::MethodCall<EncodableValue>& call,
                                        std::unique_ptr<Result> result) {
    if (call.method_name() != "read") {
      result->NotImplemented();
      return;
    }
    std::string path;
    if (const auto* args = std::get_if<EncodableMap>(call.arguments())) {
      auto it = args->find(EncodableValue("path"));
      if (it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&it->second)) path = *s;
      }
    }
    if (path.empty()) {
      result->Error("bad_args", "No picture given");
      return;
    }
    auto* done = new Done();
    done->result = std::move(result);
    HWND window = window_;
    std::thread([path, done, window]() {
      Read(Wide(path), done);
      if (!PostMessage(window, kOcrDoneMessage, 0, reinterpret_cast<LPARAM>(done))) {
        delete done;  // the window is gone
      }
    }).detach();
  });
}

Ocr::~Ocr() {}

void Ocr::OcrDone(LPARAM lparam) {
  auto* done = reinterpret_cast<Done*>(lparam);
  if (!done) return;
  if (done->ok) {
    done->result->Success(EncodableValue(std::move(done->lines)));
  } else {
    done->result->Error("ocr_failed", done->error);
  }
  delete done;
}
