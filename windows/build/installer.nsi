; Burnrate per-user installer: no administrator rights, installs to %LOCALAPPDATA%\Programs.
; Built by scripts/build-windows.sh with -DVERSION=… -DARCH=amd64|arm64 -DSRC=<folder> -DOUT=<file>.

Unicode true
SetCompressor /SOLID lzma
RequestExecutionLevel user
ManifestDPIAware true

!define NAME "Burnrate"
!define EXE "Burnrate.exe"
!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\io.github.kutluhangil.Burnrate"

!include "MUI2.nsh"
!include "LogicLib.nsh"

Name "${NAME}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\${NAME}"
InstallDirRegKey HKCU "${UNINST_KEY}" "InstallLocation"
BrandingText "${NAME} ${VERSION}"

!define MUI_ICON "${SRC}\icon.ico"
!define MUI_UNICON "${SRC}\icon.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${BUILD}\wizard.bmp"
!define MUI_UNWELCOMEFINISHPAGE_BITMAP "${BUILD}\wizard.bmp"
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${BUILD}\header.bmp"
!define MUI_HEADERIMAGE_UNBITMAP "${BUILD}\header.bmp"
!define MUI_WELCOMEPAGE_TITLE "$(WelcomeTitle)"
!define MUI_WELCOMEPAGE_TEXT "$(WelcomeText)"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Turkish"

LangString WelcomeTitle ${LANG_ENGLISH} "Welcome to Burnrate ${VERSION}"
LangString WelcomeText ${LANG_ENGLISH} "Track token usage, API-equivalent cost and active time for Claude Code, Codex, Antigravity and Gemini CLI from your Windows system tray.$\r$\n$\r$\nLogs are read locally and never leave your PC.$\r$\n$\r$\nClick Next to install Burnrate."
LangString WelcomeTitle ${LANG_TURKISH} "Burnrate ${VERSION} Kurulumuna Hoş Geldin"
LangString WelcomeText ${LANG_TURKISH} "Claude Code, Codex, Antigravity ve Gemini CLI token kullanımını, API karşılığı maliyeti ve aktif süreyi Windows sistem tepsisinden izle.$\r$\n$\r$\nKayıtlar yalnızca bilgisayarında okunur.$\r$\n$\r$\nKuruluma başlamak için İleri'ye tıkla."

VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=${LANG_ENGLISH} "ProductName" "${NAME}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=${LANG_ENGLISH} "FileDescription" "${NAME} installer"
VIAddVersionKey /LANG=${LANG_ENGLISH} "LegalCopyright" "kutluhangil"

; A running copy holds its files open: ask it to close (the core saves its ledger on the way out).
!macro StopRunning
  nsExec::Exec 'taskkill /IM "${EXE}" /T'
  Sleep 1500
  nsExec::Exec 'taskkill /F /IM "${EXE}" /T'
  nsExec::Exec 'taskkill /F /IM "burnrate-core.exe" /T'
!macroend

Function .onInit
  !insertmacro MUI_LANGDLL_DISPLAY
FunctionEnd

; The app was called UsageAI Bar before 0.5.0: remove that install, keep its settings and ledger
; (the app and the core move them to the Burnrate folders on first start).
!define LEGACY_NAME "UsageAI Bar"
!define LEGACY_DIR "$LOCALAPPDATA\Programs\${LEGACY_NAME}"
!macro RemoveLegacy
  nsExec::Exec 'taskkill /IM "${LEGACY_NAME}.exe" /T'
  Sleep 1000
  nsExec::Exec 'taskkill /F /IM "${LEGACY_NAME}.exe" /T'
  nsExec::Exec 'taskkill /F /IM "usageai-core.exe" /T'
  Delete "${LEGACY_DIR}\${LEGACY_NAME}.exe"
  Delete "${LEGACY_DIR}\usageai-core.exe"
  Delete "${LEGACY_DIR}\LICENSE.txt"
  Delete "${LEGACY_DIR}\Uninstall.exe"
  RMDir "${LEGACY_DIR}"
  Delete "$SMPROGRAMS\${LEGACY_NAME}.lnk"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\io.github.kutluhangil.UsageAIBar"
!macroend

Section "Install"
  !insertmacro StopRunning
  !insertmacro RemoveLegacy
  SetOutPath "$INSTDIR"
  File "${SRC}\${EXE}"
  File "${SRC}\burnrate-core.exe"
  File "${SRC}\LICENSE.txt"
  File "${SRC}\THIRD-PARTY.txt"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${NAME}.lnk" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINST_KEY}" "Publisher" "kutluhangil"
  WriteRegStr HKCU "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINST_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${UNINST_KEY}" "URLInfoAbout" "https://github.com/kutluhangil/Burnrate"
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINST_KEY}" "NoRepair" 1
SectionEnd

; Settings and the ledger stay, so a reinstall keeps the history; the uninstaller says where.
Section "Uninstall"
  !insertmacro StopRunning
  Delete "$INSTDIR\${EXE}"
  Delete "$INSTDIR\burnrate-core.exe"
  Delete "$INSTDIR\LICENSE.txt"
  Delete "$INSTDIR\THIRD-PARTY.txt"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${NAME}.lnk"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${NAME}"
  DeleteRegKey HKCU "${UNINST_KEY}"
SectionEnd
