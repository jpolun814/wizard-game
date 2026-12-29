# QRecognizer C++ GDExtension

Optional native accelerator for `scripts/gesture/q_recognizer.gd` built with `godot-cpp`.

When the compiled binaries are present in `bin/`, `QRecognizer` automatically uses `QRecognizerNative` (via `ClassDB.class_exists(&"QRecognizerNative")`). When they are absent, `QRecognizer` falls back to pure GDScript with identical behavior.

## Building

1. Clone `godot-cpp` matching the Godot version into `addons/q_recognizer_cpp/godot-cpp`:
   ```sh
   git clone --depth 1 --branch 4.5 https://github.com/godotengine/godot-cpp.git addons/q_recognizer_cpp/godot-cpp
   ```
2. Install `scons` (Python) and a C++ compiler (`cl`, `g++`, or `clang++`).
3. Run:
   ```sh
   cd addons/q_recognizer_cpp
   scons platform=windows target=template_debug arch=x86_64
   scons platform=windows target=template_release arch=x86_64
   ```
   Or trigger `.github/workflows/q_recognizer_cpp.yml` on GitHub Actions to build Windows, Linux, and macOS binaries and drop the contents into `bin/`.

## Thread safety

Templates are copied into contiguous `std::vector` storage once on `add_template`. Each `recognize_cloud` call copies the candidate's lazy LUT locally, so worker threads may safely query shared recognizers concurrently.
