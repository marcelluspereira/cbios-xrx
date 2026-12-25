@echo off
setlocal
rem  make.bat assembler [target]      see doc\building.txt
rem    assembler: pasmo, tniasm or zds
rem    target:    (none) = standard C-BIOS, ROMs in derived\bin
rem               xrx    = XRX board (Z380 + V9958), ROMs in derived\xrx\bin
rem               xrxram = the same, to run in SRAM (tools\ram_boot), in derived\xrxram\bin
rem               xm     = as xrxram, in the Z380's Extended mode, in derived\xm\bin
cd /d "%~dp0"
IF %1.==pasmo. GOTO TARGET
IF %1.==tniasm. GOTO TARGET
IF %1.==zds. GOTO TARGET
:NOOPT
echo usage make.bat [pasmo or tniasm or zds] [xrx or xrxram or xm]
exit /b 1

:TARGET
set CBIOS_XRX=NO
set CBIOS_RAM=NO
set CBIOS_XM=NO
set CBIOS_OUT=derived
IF %2.==. GOTO SETUP
set CBIOS_XRX=YES
set CBIOS_OUT=derived\xrx
IF /I %2.==xrx. GOTO SETUP
set CBIOS_RAM=YES
set CBIOS_OUT=derived\xrxram
IF /I %2.==xrxram. GOTO SETUP
IF /I NOT %2.==xm. GOTO NOOPT
set CBIOS_XM=YES
set CBIOS_OUT=derived\xm

:SETUP
mkdir derived\asm 2> NUL
mkdir %CBIOS_OUT%\bin 2> NUL
mkdir %CBIOS_OUT%\lst 2> NUL
rem -- TODO: get the SVN version of Changelog into version.asm
set /p CBIOS_VER=<version.txt
echo   db "C-BIOS %CBIOS_VER%      cbios.sf.net"> derived\asm\version.asm
echo TARGET_XRX:     equ     %CBIOS_XRX%> derived\asm\options.asm
echo RAM_BUILD:      equ     %CBIOS_RAM%>> derived\asm\options.asm
echo XM_BUILD:       equ     %CBIOS_XM%>> derived\asm\options.asm

IF %1.==pasmo. call :FINDPASMO
IF NOT %1.==zds. GOTO ASM
call :FINDZDS
IF ERRORLEVEL 1 exit /b 1
powershell -NoProfile -ExecutionPolicy Bypass -File tools\preprocess_zds.ps1 -SourceDir src -OutputDir derived\zdsasm -VersionFile version.txt
IF ERRORLEVEL 1 exit /b 1

:ASM
set CBIOS_FAILED=
cd src
IF %CBIOS_RAM%==YES GOTO ROMS_RAM
IF %CBIOS_XRX%==YES GOTO ROMS_XRX
FOR %%i IN (main_msx1;main_msx2;main_msx2+) DO call :ROM %%i %1
FOR %%i IN (basic;sub;music;disk;logo_msx1;logo_msx2;logo_msx2+) DO call :ROM %%i %1
FOR %%i IN (main_msx1_eu;main_msx2_eu;main_msx2+_eu) DO call :ROM %%i %1
FOR %%i IN (main_msx1_jp;main_msx2_jp;main_msx2+_jp) DO call :ROM %%i %1
FOR %%i IN (main_msx1_br;main_msx2_br;main_msx2+_br) DO call :ROM %%i %1
GOTO END
:ROMS_XRX
rem -- the board has a V9958
FOR %%i IN (main_msx2+;main_msx2+_eu;main_msx2+_jp;main_msx2+_br) DO call :ROM %%i %1
FOR %%i IN (basic;sub;music;disk) DO call :ROM %%i %1
GOTO END
:ROMS_RAM
FOR %%i IN (main_msx2+;sub) DO call :ROM %%i %1
:END
cd ..
IF NOT "%CBIOS_FAILED%"=="" echo FAILED:%CBIOS_FAILED%
IF NOT "%CBIOS_FAILED%"=="" exit /b 1
echo Done: %CBIOS_OUT%\bin
exit /b 0

:ROM
call ..\build %1 %2
IF ERRORLEVEL 1 set CBIOS_FAILED=%CBIOS_FAILED% %1
exit /b 0

:FINDPASMO
rem -- set PASMO to use another one
IF NOT "%PASMO%"=="" exit /b 0
set PASMO=pasmo
where pasmo > NUL 2> NUL
IF ERRORLEVEL 1 IF EXIST "%USERPROFILE%\msxtools\pasmo.exe" set PASMO=%USERPROFILE%\msxtools\pasmo.exe
exit /b 0

:FINDZDS
rem -- The installed zma.exe is marked "run as administrator" by its path. A copy in another folder,
rem    started with RunAsInvoker, needs no elevation. Set ZDS_BIN to use another copy.
set __COMPAT_LAYER=RunAsInvoker
IF NOT "%ZDS_BIN%"=="" GOTO ZDSCHECK
set ZDS_BIN=%LOCALAPPDATA%\xrx-release-tools\zds_3.68\bin
IF EXIST "%ZDS_BIN%\zma.exe" exit /b 0
xcopy "%ProgramFiles(x86)%\ZiLOG\ZDS_3.68\bin" "%ZDS_BIN%" /e /i /q /y > NUL
:ZDSCHECK
IF EXIST "%ZDS_BIN%\zma.exe" exit /b 0
echo ZDS 3.68 not found: install it, or set ZDS_BIN to its bin folder
exit /b 1
