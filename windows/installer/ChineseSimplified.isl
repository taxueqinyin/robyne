; Robyne — Simplified Chinese messages for the Inno Setup wizard.
;
; A deliberately partial translation: only the strings a normal install and
; uninstall put on screen are listed. Inno Setup fills every message left out
; from Default.isl (English), so this file cannot go stale against a new
; release of Inno Setup and cannot break the wizard by missing a line.
;
; LanguageCodePage=0 marks the file as UTF-8.

[LangOptions]
LanguageName=简体中文
LanguageID=$0804
LanguageCodePage=0

[Messages]
SetupAppTitle=安装
SetupWindowTitle=安装 - %1
UninstallAppTitle=卸载
UninstallAppFullTitle=卸载 %1
ConfirmTitle=确认
ErrorTitle=错误
SetupLdrStartupMessage=即将安装 %1。是否继续？
SetupAppRunningError=安装程序检测到 %1 正在运行。%n%n请先关闭它，然后点击“确定”继续，或点击“取消”退出。
UninstallAppRunningError=卸载程序检测到 %1 正在运行。%n%n请先关闭它，然后点击“确定”继续，或点击“取消”退出。
ExitSetupTitle=退出安装
ExitSetupMessage=安装尚未完成。如果现在退出，%1 将不会被安装。%n%n你可以在以后重新运行安装程序。%n%n确定退出安装吗？
ButtonBack=< 上一步(&B)
ButtonNext=下一步(&N) >
ButtonInstall=安装(&I)
ButtonOK=确定
ButtonCancel=取消
ButtonFinish=完成(&F)
ButtonBrowse=浏览(&R)...
ButtonWizardBrowse=浏览(&R)...
ButtonNewFolder=新建文件夹(&M)
ClickNext=点击“下一步”继续，或点击“取消”退出安装。
WelcomeLabel1=欢迎使用 [name] 安装向导
WelcomeLabel2=此向导将把 [name/ver] 安装到你的电脑。%n%n建议在继续之前关闭所有其他应用程序。
WizardSelectDir=选择安装位置
SelectDirDesc=[name] 应该安装到哪里？
SelectDirLabel3=安装程序将把 [name] 安装到下面的文件夹。
SelectDirBrowseLabel=点击“下一步”继续。如果想安装到其他文件夹，请点击“浏览”。
DiskSpaceMBLabel=至少需要 [mb] MB 的可用磁盘空间。
DiskSpaceWarningTitle=磁盘空间不足
DiskSpaceWarning=安装至少需要 %1 KB 可用空间，而所选磁盘只剩 %2 KB。%n%n是否仍要继续？
WizardSelectTasks=选择附加任务
SelectTasksDesc=需要执行哪些附加任务？
SelectTasksLabel2=选择安装 [name] 时要执行的附加任务，然后点击“下一步”。
WizardReady=准备安装
ReadyLabel1=现在可以开始把 [name] 安装到你的电脑了。
ReadyLabel2a=点击“安装”开始安装，或点击“上一步”查看并修改设置。
ReadyLabel2b=点击“安装”开始安装。
ReadyMemoDir=安装位置:
ReadyMemoGroup=开始菜单文件夹:
ReadyMemoTasks=附加任务:
WizardInstalling=正在安装
InstallingLabel=正在安装 [name]，请稍候。
PreparingDesc=安装程序正在准备安装 [name]。
StatusClosingApplications=正在关闭应用程序...
StatusCreateDirs=正在创建文件夹...
StatusExtractFiles=正在解压文件...
StatusCreateIcons=正在创建快捷方式...
StatusCreateRegistryEntries=正在写入注册表...
StatusSavingUninstall=正在保存卸载信息...
StatusRunProgram=正在完成安装...
StatusRollback=正在撤销更改...
FinishedHeadingLabel=[name] 安装完成
FinishedLabel=安装程序已完成 [name] 的安装。
FinishedLabelNoIcons=安装程序已完成 [name] 的安装。
ClickFinish=点击“完成”退出安装程序。
ConfirmUninstall=确定要完全删除 %1 及其所有组件吗？
UninstallStatusLabel=正在从你的电脑中移除 %1，请稍候。
StatusUninstalling=正在卸载 %1...
ErrorCloseApplications=安装程序无法自动关闭所有应用程序。建议先手动关闭正在使用待更新文件的程序，然后继续。
ErrorCreatingDir=安装程序无法创建文件夹“%1”
ErrorCopying=复制文件时出错:
ErrorExecutingProgram=无法运行此文件:%n%1
ErrorOpeningReadme=打开自述文件时出错。

; Inno Setup looks custom messages up in [CustomMessages], not [Messages]:
; this is where the task checkbox, the shortcut names and the finish-page
; entry come from.
[CustomMessages]
NameAndVersion=%1 版本 %2
AdditionalIcons=附加快捷方式:
CreateDesktopIcon=创建桌面快捷方式(&D)
UninstallProgram=卸载 %1
LaunchProgram=运行 %1
RobyneIsRunning=Robyne 正在运行，安装程序需要先关闭它才能更新文件。%n%n是否关闭 Robyne 并继续安装？
RobyneStillRunning=Robyne 没能关闭。请手动退出 Robyne，然后重新运行安装程序。
