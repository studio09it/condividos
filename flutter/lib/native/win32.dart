import 'dart:ffi' hide Size;
import 'dart:io' show pid;

import 'package:ffi/ffi.dart';

import 'package:win32/win32.dart' as win32;

/// Get windows target build number.
///
/// [Note]
/// Please use this function wrapped with `Platform.isWindows`.
int getWindowsTargetBuildNumber_() {
  final rtlGetVersion = DynamicLibrary.open('ntdll.dll').lookupFunction<
      Void Function(Pointer<win32.OSVERSIONINFOEX>),
      void Function(Pointer<win32.OSVERSIONINFOEX>)>('RtlGetVersion');
  final osVersionInfo = _getOSVERSIONINFOEXPointer();
  rtlGetVersion(osVersionInfo);
  int buildNumber = osVersionInfo.ref.dwBuildNumber;
  calloc.free(osVersionInfo);
  return buildNumber;
}

/// Get Windows OS version pointer
///
/// [Note]
/// Please use this function wrapped with `Platform.isWindows`.
Pointer<win32.OSVERSIONINFOEX> _getOSVERSIONINFOEXPointer() {
  final pointer = calloc<win32.OSVERSIONINFOEX>();
  pointer.ref
    ..dwOSVersionInfoSize = sizeOf<win32.OSVERSIONINFOEX>()
    ..dwBuildNumber = 0
    ..dwMajorVersion = 0
    ..dwMinorVersion = 0
    ..dwPlatformId = 0
    ..szCSDVersion = ''
    ..wServicePackMajor = 0
    ..wServicePackMinor = 0
    ..wSuiteMask = 0
    ..wProductType = 0
    ..wReserved = 0;
  return pointer;
}

/// CondividOS: la finestra che ha la tastiera; 0 se è di questo programma.
///
/// [Note]
/// Please use this function wrapped with `Platform.isWindows`.
int finestraConTastiera_() {
  final finestra = win32.GetForegroundWindow();
  final chi = calloc<Uint32>();
  win32.GetWindowThreadProcessId(finestra, chi);
  final mia = chi.value == pid;
  calloc.free(chi);
  return mia ? 0 : finestra;
}

/// CondividOS: dà la tastiera a [finestra]. Se intanto si è chiusa non fa nulla.
///
/// [Note]
/// Please use this function wrapped with `Platform.isWindows`.
void daiTastiera_(int finestra) => win32.SetForegroundWindow(finestra);
