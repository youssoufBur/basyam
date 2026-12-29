#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// Basyam déjà ouvert : lui confier les liens reçus, puis s'arrêter. Une seule
// instance écrit ainsi l'historique et les onglets.
bool HandOverToRunningInstance(const std::vector<std::string>& arguments) {
  HWND window = nullptr;
  // La première instance peut être encore en train de créer sa fenêtre.
  for (int i = 0; i < 50 && window == nullptr; ++i) {
    window = ::FindWindowW(L"BASYAM_FENETRE", nullptr);
    if (window == nullptr) {
      ::Sleep(100);
    }
  }
  if (window == nullptr) {
    return false;
  }
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  ::AllowSetForegroundWindow(process);

  std::string message;
  for (const auto& argument : arguments) {
    message += argument;
    message += '\n';
  }
  COPYDATASTRUCT data = {};
  data.dwData = kBasyamOpenMessage;
  data.cbData = static_cast<DWORD>(message.size());
  data.lpData = message.data();
  DWORD_PTR result = 0;
  ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                        reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                        5000, &result);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  HANDLE instance_lock =
      ::CreateMutexW(nullptr, FALSE, L"Local\\bf.eliteit.basyam");
  if (::GetLastError() == ERROR_ALREADY_EXISTS &&
      HandOverToRunningInstance(command_line_arguments)) {
    return EXIT_SUCCESS;
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 800);
  if (!window.Create(L"Basyam", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_lock != nullptr) {
    ::CloseHandle(instance_lock);
  }
  return EXIT_SUCCESS;
}
