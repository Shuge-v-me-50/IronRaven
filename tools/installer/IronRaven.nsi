; Built by tools/package.py from the same files as the portable Windows ZIP.
Unicode true
RequestExecutionLevel user
ManifestDPIAware true
SetCompressor /SOLID lzma
SetCompressorDictSize 32
AllowSkipFiles off
!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "FileFunc.nsh"

!define APP "铁鸦战记"
!define ARP "Software\Microsoft\Windows\CurrentVersion\Uninstall\IronRaven"
!define PAYLOAD "..\..\build\Windows"
Name "${APP}"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\IronRaven"
InstallDirRegKey HKCU "${ARP}" "InstallLocation"
BrandingText "Iron Raven  ${VERSION}  ·  Windows x64"
VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=2052 "ProductName" "${APP}"
VIAddVersionKey /LANG=2052 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=2052 "FileVersion" "${VERSION}.0"
VIAddVersionKey /LANG=2052 "FileDescription" "${APP} 安装程序"
VIAddVersionKey /LANG=2052 "LegalCopyright" "Godot 引擎版权信息见随附的 Godot-COPYRIGHT.txt"

!define MUI_ICON "IronRaven.ico"
!define MUI_UNICON "IronRaven.ico"
!define MUI_WELCOMEFINISHPAGE_BITMAP "welcome.bmp"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "安装《${APP}》"
!define MUI_WELCOMEPAGE_TEXT "中文单机战棋游戏  ·  ${VERSION}$\r$\n$\r$\n指挥佣兵小队完成三场战役，或在关卡工坊中设计自己的战场。$\r$\n$\r$\n游戏可离线运行，无需另装 Godot。安装程序只为当前用户创建开始菜单快捷方式。$\r$\n$\r$\n如果游戏正在运行，请先退出游戏。"
!insertmacro MUI_PAGE_WELCOME
!define MUI_DIRECTORYPAGE_TEXT_TOP "请选择本人可写入的空文件夹。更新游戏时请保留原安装位置。存档和工坊地图将单独保存在用户目录中。"
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE CheckDestination
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "《${APP}》已安装"
!define MUI_FINISHPAGE_TEXT "从开始菜单打开游戏，选择「战役委托」开始第一战。按 F1 查看手册，按 E 进入关卡工坊。"
!define MUI_FINISHPAGE_RUN "$INSTDIR\IronRaven.exe"
!define MUI_FINISHPAGE_RUN_TEXT "启动《${APP}》"
!define MUI_FINISHPAGE_SHOWREADME "$INSTDIR\README.txt"
!define MUI_FINISHPAGE_SHOWREADME_TEXT "查看中文试玩说明"
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "即将移除《${APP}》的程序文件和开始菜单快捷方式。$\r$\n战役存档、设置和工坊地图都会保留。"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

Function .onInit
  SetShellVarContext current
  ${Unless} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "本版本需要 64 位 Windows。" /SD IDOK
    Abort
  ${EndUnless}
FunctionEnd

Function CheckDestination
  ReadRegStr $0 HKCU "${ARP}" "InstallLocation"
  ${If} $0 != ""
    ${If} $0 != $INSTDIR
      MessageBox MB_OK|MB_ICONSTOP "已安装到 $0。请使用原位置，或先卸载旧版再更换目录。" /SD IDOK
      Abort
    ${EndIf}
    Return
  ${EndIf}
  ; A fresh install must not overwrite unrelated files in a selected directory.
  FindFirst $0 $1 "$INSTDIR\*"
  ${While} $1 != ""
    ${If} $1 != "."
    ${AndIf} $1 != ".."
      FindClose $0
      MessageBox MB_OK|MB_ICONSTOP "这个文件夹里已有其他文件，请选择一个空文件夹。" /SD IDOK
      Abort
    ${EndIf}
    FindNext $0 $1
  ${EndWhile}
  FindClose $0
FunctionEnd

Section "游戏"
  Call CheckDestination
  SetOutPath "$INSTDIR"
  File "${PAYLOAD}\IronRaven.exe"
  File "${PAYLOAD}\README.txt"
  File "${PAYLOAD}\Godot-LICENSE.txt"
  File "${PAYLOAD}\Godot-COPYRIGHT.txt"
  ClearErrors
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\IronRaven.exe"
  WriteRegStr HKCU "${ARP}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${ARP}" "DisplayName" "${APP} (Iron Raven)"
  WriteRegStr HKCU "${ARP}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${ARP}" "DisplayIcon" "$INSTDIR\IronRaven.exe,0"
  WriteRegStr HKCU "${ARP}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${ARP}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${ARP}" "NoModify" 1
  WriteRegDWORD HKCU "${ARP}" "NoRepair" 1
  IfErrors 0 +2
    Abort "创建快捷方式或注册卸载程序失败。请检查当前用户的写入权限。"
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${ARP}" "EstimatedSize" $0
SectionEnd

Function un.onInit
  SetShellVarContext current
  ReadRegStr $0 HKCU "${ARP}" "InstallLocation"
  ${If} $0 != $INSTDIR
    MessageBox MB_OK|MB_ICONSTOP "请从 Windows 的「已安装的应用」中卸载游戏。" /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

Section "Uninstall"
  ClearErrors
  Delete "$INSTDIR\IronRaven.exe"
  IfErrors 0 +2
    Abort "请先退出游戏，再重新卸载。"
  Delete "$INSTDIR\README.txt"
  Delete "$INSTDIR\Godot-LICENSE.txt"
  Delete "$INSTDIR\Godot-COPYRIGHT.txt"
  Delete "$SMPROGRAMS\${APP}.lnk"
  DeleteRegKey HKCU "${ARP}"
  Delete "$INSTDIR\Uninstall.exe"
  ; Keep player-created files and all saves, including workshop maps.
  RMDir "$INSTDIR"
SectionEnd
