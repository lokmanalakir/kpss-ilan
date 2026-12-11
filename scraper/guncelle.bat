@echo off
chcp 65001 >nul
set PYTHONUTF8=1
cd /d C:\src\kpss_ilan

rem "guncelle.bat eskiyse": liste son 6 saat icinde yayinlandiysa hicbir sey yapma.
rem Saatlik ve oturum acilisi gorevleri bu sekilde calisir; PowerShell calismazsa yine de guncellenir.
if /i "%~1"=="eskiyse" (
  powershell -NoProfile -Command "if (((Get-Date) - (Get-Item 'assets\meta.json').LastWriteTime).TotalHours -lt 6) { exit 3 } else { exit 0 }"
  if errorlevel 3 exit /b 0
)

echo ==== %date% %time% >> scraper\guncelle.log

git pull --rebase --autostash >> scraper\guncelle.log 2>&1

set DENEME=0
:tekrar
python scraper\main.py >> scraper\guncelle.log 2>&1
if not errorlevel 1 goto basarili
set /a DENEME=DENEME+1
echo Deneme %DENEME% basarisiz >> scraper\guncelle.log
if %DENEME% GEQ 3 goto hata
rem ag baglantisi uykudan donunce gecikebilir: 90 sn bekle (ping, zamanlanmis gorevde de calisir)
ping -n 91 127.0.0.1 >nul
goto tekrar

:hata
echo HATA: scraper basarisiz, yayinlanmadi >> scraper\guncelle.log
exit /b 1

:basarili
git add assets\ilanlar.json assets\disarida.json assets\meta.json
git diff --cached --quiet
if errorlevel 1 (
  git commit -m "Veri guncellendi" >> scraper\guncelle.log 2>&1
  git push >> scraper\guncelle.log 2>&1
  if errorlevel 1 (
    echo HATA: push basarisiz >> scraper\guncelle.log
    exit /b 1
  )
  echo Yayinlandi >> scraper\guncelle.log
) else (
  echo Degisiklik yok >> scraper\guncelle.log
)
exit /b 0