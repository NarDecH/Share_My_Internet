@echo off
rem ============================================================
rem  Share My Internet - launcher
rem  ดับเบิลคลิกไฟล์นี้เพื่อเปิดโปรแกรม (จะขอสิทธิ์ admin อัตโนมัติ)
rem ============================================================
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Share-My-Internet.ps1"
