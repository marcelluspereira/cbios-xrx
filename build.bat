@echo off
IF %2.==. GOTO NOOPT
IF "%CBIOS_OUT%"=="" GOTO NOOPT
echo Assembling %1.asm
set ROM=..\%CBIOS_OUT%\bin\cbios_%1.rom
set LST=..\%CBIOS_OUT%\lst\cbios_%1
if exist "%ROM%" del "%ROM%"
goto %2
:NOOPT
echo Error! build.bat should be called from make.bat, please run make.bat
goto error
:tniasm
tniasm ..\tools\tniasm-compat %1.asm %ROM% %LST%.sym 1> NUL
if errorlevel 1 goto error
GOTO no_error
:pasmo
"%PASMO%" -d %1.asm %ROM% > %LST%.sym
if errorlevel 1 goto error
goto no_error
:zds
mkdir ..\%CBIOS_OUT%\obj 2> NUL
mkdir ..\%CBIOS_OUT%\hex 2> NUL
pushd ..\derived\zdsasm
"%ZDS_BIN%\zma.exe" -pZ380 -I. -I..\asm -l..\%LST%.lst -o..\..\%CBIOS_OUT%\obj\cbios_%1.o %1.asm > ..\%LST%.out 2>&1
set ZDS_ERROR=%errorlevel%
popd
if not "%ZDS_ERROR%"=="0" goto error
findstr /C:"ZMA-E" %LST%.lst > NUL
if not errorlevel 1 goto error
"%ZDS_BIN%\Zld.exe" -A -a -o ..\%CBIOS_OUT%\hex\cbios_%1.hex ..\%CBIOS_OUT%\obj\cbios_%1.o >> %LST%.out 2>&1
if errorlevel 1 goto error
set ZDS_BASE=0x4000
set ZDS_SIZE=16384
echo %1 | findstr /B /C:"main_" > NUL && set ZDS_BASE=0 && set ZDS_SIZE=32768
echo %1 | findstr /B /C:"logo_" > NUL && set ZDS_BASE=0x8000
if /I "%1"=="sub" set ZDS_BASE=0
powershell -NoProfile -ExecutionPolicy Bypass -File ..\tools\intelhex_to_bin.ps1 ..\%CBIOS_OUT%\hex\cbios_%1.hex %ROM% -Base %ZDS_BASE% -Size %ZDS_SIZE%
if errorlevel 1 goto error
goto no_error
:error
exit /b 1
:no_error
if not exist "%ROM%" exit /b 1
exit /b 0
