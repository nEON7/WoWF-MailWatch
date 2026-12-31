@echo off
setlocal EnableDelayedExpansion
title MailWatch - install and link licences
rem the game path can be passed as a parameter; otherwise the script asks if the default does not exist
set "WOW=%~1"
if not defined WOW set "WOW=C:\_GameZ\World of Warcraft"
if not exist "%WOW%\" set /p "WOW=Path to the World of Warcraft folder: "

tasklist | findstr /I /B /L /C:"Wow.exe" /C:"WowT.exe" /C:"WowB.exe" /C:"WowClassic" >nul
if not errorlevel 1 (
  echo WoW is running. Close all WoW clients and run this script again.
  pause
  exit /b 1
)

echo.
echo Game versions in %WOW%:
set n=0
for /D %%V in ("%WOW%\_*_") do (
  if exist "%%V\WTF\Account" (
    set /a n+=1
    set "V!n!=%%V"
    echo   !n! = %%~nxV
  )
)
if %n%==0 (
  echo No game version with a WTF\Account folder was found.
  pause
  exit /b 1
)
set /p "SEL=Version number: "
set "GAME=!V%SEL%!"
if not defined GAME (
  echo Invalid choice.
  pause
  exit /b 1
)
set "ACC=%GAME%\WTF\Account"

rem --- install the addon if it is next to this script ---
if exist "%~dp0MailWatch\MailWatch.toc" (
  xcopy /E /I /Y "%~dp0MailWatch" "%GAME%\Interface\AddOns\MailWatch" <nul >nul
  echo MailWatch addon installed to %GAME%\Interface\AddOns\MailWatch
)

echo.
echo Licences:
set m=0
for /D %%A in ("%ACC%\*") do (
  if /I not "%%~nxA"=="SavedVariables" (
    set /a m+=1
    set "A!m!=%%~nxA"
    echo   !m! = %%~nxA
  )
)
if %m% LSS 2 (
  echo Fewer than 2 licences here, nothing to link.
  pause
  exit /b 0
)
set /p "MS=Number of the MAIN licence - its SavedVariables will be shared: "
set "MASTER=!A%MS%!"
if not defined MASTER (
  echo Invalid choice.
  pause
  exit /b 1
)
set "MDIR=%ACC%\%MASTER%\SavedVariables"
if not exist "%MDIR%" mkdir "%MDIR%"

echo.
echo All other licences will be linked to %MASTER%.
echo Their original SavedVariables will be renamed to SavedVariables_backup.
set /p "OK=Continue? Y/N: "
if /I not "%OK%"=="Y" exit /b 0

echo.
for /D %%A in ("%ACC%\*") do (
  if /I not "%%~nxA"=="SavedVariables" if /I not "%%~nxA"=="%MASTER%" call :link "%%~nxA"
)
echo.
echo Done. In game, open the mailbox once on every character.
pause
exit /b 0

:link
set "NAME=%~1"
set "T=%ACC%\%NAME%"
dir /AL /B "%T%" 2>nul | findstr /X /I "SavedVariables" >nul
if not errorlevel 1 (
  echo   %NAME%: already linked, skipping
  exit /b
)
if not exist "%T%\SavedVariables" goto mk
set "BK=SavedVariables_backup"
set k=1
:bk
if not exist "%T%\%BK%" goto bkok
set /a k+=1
set "BK=SavedVariables_backup%k%"
goto bk
:bkok
ren "%T%\SavedVariables" "%BK%"
if errorlevel 1 (
  echo   %NAME%: cannot rename SavedVariables, skipping
  exit /b
)
rem addon settings missing from the main licence are copied into it
robocopy "%T%\%BK%" "%MDIR%" /XC /XN /XO /NFL /NDL /NJH /NJS /NP >nul
:mk
mklink /J "%T%\SavedVariables" "%MDIR%" >nul
if errorlevel 1 (
  echo   %NAME%: ERROR while linking
) else (
  echo   %NAME%: linked
)
exit /b
