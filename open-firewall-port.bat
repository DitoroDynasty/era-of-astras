@echo off
rem Lets Era of Astra's receive online players on UDP port 24680.
rem Right-click this file and choose "Run as administrator".
netsh advfirewall firewall add rule name="Era of Astras" dir=in action=allow protocol=UDP localport=24680
echo.
echo Done. You can close this window.
pause
