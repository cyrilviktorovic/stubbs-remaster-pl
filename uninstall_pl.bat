@echo off
setlocal
chcp 65001 >nul

set "SCRIPT_DIR=%~dp0"
set "PATCH_DIR=%SCRIPT_DIR%patch_files"
set "QUIET=0"
set "TARGET_DIR="
set "CANDIDATE_DIR="

:parse_args
if "%~1"=="" goto :args_done
if /I "%~1"=="/quiet" (
    set "QUIET=1"
) else if "%TARGET_DIR%"=="" (
    set "TARGET_DIR=%~1"
)
shift
goto :parse_args
:args_done

echo ============================================================
echo   Stubbs the Zombie (2021 Remaster) - Usuwanie lokalizacji
echo ============================================================
echo.

if not exist "%PATCH_DIR%\patcher_stubbs_pl.ps1" (
    echo [ERROR] Nie znaleziono folderu patch_files obok deinstalatora!
    if "%QUIET%"=="0" (
        echo Nacisnij dowolny klawisz, aby zakonczyc...
        pause >nul
    )
    exit /b 1
)

if not "%TARGET_DIR%"=="" (
    call :normalize_dir
    if "%QUIET%"=="1" goto :validate_target
    set "CANDIDATE_DIR=%TARGET_DIR%"
    goto :confirm_candidate
)

for /f "usebackq delims=" %%P in (`powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode detect_uninstall -PatchDir "%PATCH_DIR%"`) do (
    set "CANDIDATE_DIR=%%P"
)

if not "%CANDIDATE_DIR%"=="" (
    if "%QUIET%"=="1" (
        set "TARGET_DIR=%CANDIDATE_DIR%"
        call :normalize_dir
        goto :validate_target
    )
    goto :confirm_candidate
)

if "%QUIET%"=="1" (
    echo [ERROR] Nie znaleziono kopii zapasowej backup_before_pl!
    exit /b 1
)

echo Nie wykryto automatycznie folderu gry z zainstalowana polska lokalizacja.
goto :pick_folder

:confirm_candidate
set "TARGET_DIR=%CANDIDATE_DIR%"
call :normalize_dir
echo Wykryto folder z zainstalowana polska lokalizacja:
echo   "%TARGET_DIR%"
echo.
echo   [1] Usun polska lokalizacje i przywroc oryginal (Enter lub 1)
echo   [2] Wybierz inny folder
echo   [0] Anuluj
echo.
set "CHOICE="
set /p "CHOICE=Twoj wybor [1]: "
if defined CHOICE set "CHOICE=%CHOICE:"=%"
if "%CHOICE%"=="" goto :validate_target
if "%CHOICE%"=="1" goto :validate_target
if "%CHOICE%"=="2" goto :pick_folder
if "%CHOICE%"=="0" (
    echo Usuwanie anulowane.
    exit /b 0
)
echo Nieprawidlowy wybor.
goto :confirm_candidate

:pick_folder
set "TARGET_DIR="
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Sta -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode pick_folder -PatchDir "%PATCH_DIR%" -PromptText "Wybierz folder gry Stubbs the Zombie (2021) do usuniecia polskiej lokalizacji"`) do (
    set "TARGET_DIR=%%P"
)
if not "%TARGET_DIR%"=="" (
    call :normalize_dir
    goto :validate_target
)

:manual_input
echo.
echo Wpisz pelna sciezke do folderu gry (lub 0 aby anulowac):
set "TARGET_DIR="
set /p "TARGET_DIR=> "
if not defined TARGET_DIR goto :manual_input
set "TARGET_DIR=%TARGET_DIR:"=%"
if "%TARGET_DIR%"=="" goto :manual_input
if "%TARGET_DIR%"=="0" exit /b 0
call :normalize_dir
goto :validate_target

:validate_target
if not exist "%TARGET_DIR%\backup_before_pl\maps64_backup.json" (
    echo.
    echo [ERROR] Brak folderu backup_before_pl w:
    echo   "%TARGET_DIR%"
    if "%QUIET%"=="1" exit /b 1
    goto :pick_folder
)

echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%PATCH_DIR%\patcher_stubbs_pl.ps1" -Mode "uninstall" -GameDir "%TARGET_DIR%" -PatchDir "%PATCH_DIR%"
if errorlevel 1 goto :err

echo.
echo ============================================================
echo   Oryginalne pliki gry zostaly pomyslnie przywrocone!
echo ============================================================
echo.
if "%QUIET%"=="0" (
    echo Nacisnij dowolny klawisz, aby zakonczyc...
    pause >nul
)
exit /b 0

:err
echo.
echo [ERROR] Nie udalo sie przywrocic plikow. Zamknij gre i sprobuj ponownie.
if "%QUIET%"=="0" (
    echo Nacisnij dowolny klawisz, aby zakonczyc...
    pause >nul
)
exit /b 1

:normalize_dir
set "TARGET_DIR=%TARGET_DIR:"=%"
if "%TARGET_DIR:~-1%"=="\" set "TARGET_DIR=%TARGET_DIR:~0,-1%"
exit /b 0
