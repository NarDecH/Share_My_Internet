# Share My Internet — Windows Internet Sharing (ICS) Manager

![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-blue) ![PowerShell](https://img.shields.io/badge/PowerShell-5.1-blueviolet) ![License](https://img.shields.io/badge/license-MIT-green)

**English** · [ภาษาไทย (ด้านล่าง)](#ภาษาไทย--คู่มือฉบับเต็ม)

A small PowerShell + WinForms tool that shares your internet connection from one network adapter (LAN / Wi-Fi / USB tethering) to other adapters on the same PC — using the built-in **Windows Internet Connection Sharing (ICS)**. No installation needed.

![Screenshot](docs/screenshot-gui.png)

## Features

- **Detects which adapter has internet** — green rows with ✔
- **Pick source (Public) and target (Private) adapters** with a few clicks (1 source, many targets)
- **Auto-restore after reboot** — a logon Scheduled Task starts a tray watcher that re-applies your saved config
- **Self-healing** — the tray watcher checks the network every 10 seconds and re-applies the config when adapters change or sharing disappears (🟢 sharing / 🔴 idle)
- **DHCP restore** — when you stop sharing, the target adapter's original IP/DNS settings are restored automatically
- **Remembers your setup** — the saved source and target adapters are selected again on the next launch
- **One instance only** — a second launch brings the running window forward instead of starting a second watcher
- **Full log** — the window writes to `apply.log` too, not only the tray
- **Service-wedge recovery** — automatically restarts the ICS service when Windows refuses to re-enable sharing (`0x80040201` bug)
- **Thai / English UI** — toggle with the 🌐 button
- Utility buttons: open `apply.log`, open Network Connections, About

## Quick start

1. Double-click **`ShareMyInternet.bat`** → accept the admin prompt (UAC)
2. Click **Refresh / Check internet** → pick the adapter with internet → **Set as source**
3. Pick the adapter you want to share to → **Set as target**
4. **▶ Start sharing**
5. To survive reboots: **Enable auto-restore after reboot**

> The tray icon (🟢/🔴) keeps watching after you close the window. Right-click it to start/stop sharing or exit.
> On Windows 11 a new icon starts in the hidden-icons pane (the `^` arrow near the clock). Pin it to keep it visible.
> **Stop all sharing** asks whether to remove the logon task too. If you answer Yes, nothing re-enables sharing after a reboot.

## Limitations

- Only **1 source** adapter, but **many targets** (Windows ICS rule)
- ICS sets the target adapter's IP to `192.168.137.1` and serves DHCP in `192.168.137.x`
- ICS does **not** broadcast a new Wi-Fi network — use Windows *Mobile hotspot* for that
- Must run as administrator (the app elevates itself)

---

# ภาษาไทย — คู่มือฉบับเต็ม

โปรแกรมสำหรับแชร์อินเตอร์เน็ตจากการ์ดเครือข่ายหนึ่งตัว (LAN / Wi-Fi / USB tethering) ไปยังการ์ดอื่นของเครื่องเดียวกัน
โดย **เช็คให้ว่าการ์ดไหนมีอินเตอร์เน็ต**, ให้กดเลือกเองว่าจะแชร์ไปที่ไหน, และตั้งค่าได้ว่า
**หลังรีสตาร์ท Windows ให้กลับมาแชร์แบบเดิมอัตโนมัติ**

ทำงานบน Windows 10 / 11 โดยไม่ต้องติดตั้งโปรแกรมเพิ่ม (ใช้ PowerShell ที่มีในตัวเครื่อง + Windows ICS มาตรฐาน)

## ไฟล์ในโปรเจกต์

| ไฟล์ | หน้าที่ |
|---|---|
| `ShareMyInternet.bat` | **ตัวเปิดโปรแกรม — ดับเบิลคลิกไฟล์นี้** (หรือ shortcut "Share My Internet" บนหน้าจอ) |
| `Share-My-Internet.ps1` | ตัวโปรแกรมหลัก (ห้ามลบ) |
| `config.json` | เกิดตอนใช้งาน — เก็บค่าต้นทาง/ปลายทาง/ภาษา/สำรองค่า IP เดิม |
| `apply.log` | เกิดตอนใช้งาน — บันทึกการทำงานทุกโหมด (หน้าจอ + tray) |
| `docs/app.ico` | ไอคอนโปรแกรม (ใช้กับ shortcut) |

## วิธีใช้งาน

1. **ดับเบิลคลิก `ShareMyInternet.bat`** → กด "Yes" ที่หน้าจอขอสิทธิ์ admin
2. โปรแกรมแสดงตารางการ์ด พร้อมคอลัมน์ **"อินเตอร์เน็ต"** (✔ มี = แถวสีเขียว)
3. คลิกเลือกการ์ดที่มีอินเตอร์เน็ต → **"เลือกเป็นต้นทาง (มีเน็ต)"**
4. คลิกเลือกการ์ดที่จะปล่อยเน็ตให้ → **"เลือกเป็นปลายทาง (แชร์ให้)"** (เลือกได้หลายการ์ด)
5. **"▶ เริ่มแชร์อินเตอร์เน็ต"** — เสร็จ!
6. ถ้าอยากให้ **รีสตาร์ทแล้วแชร์ต่อเนื่องอัตโนมัติ** → **"ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท"**

### ไอคอน Tray (🟢/🔴)

- ปิดหน้าต่าง (❌) โปรแกรมจะ**ย่อไปที่ tray** และยังคอยเฝ้าระวังอยู่ — ไม่ได้ปิดโปรแกรม
- ไอคอนบอกสถานะ: 🟢 = กำลังแชร์, 🔴 = ไม่ได้แชร์ (ชี้เมาส์ดูรายละเอียดได้)
- **คลิกขวาที่ไอคอน**: เปิดหน้าต่างหลัก / เริ่มแชร์ตามค่าที่บันทึกไว้ / หยุดแชร์ทั้งหมด / **ออกจากโปรแกรม**
- ทุก 10 วินาทีโปรแกรมจะตรวจว่าสถานะจริงตรงกับค่าที่บันทึกไว้ไหม ถ้าเพี้ยน (เช่น Wi-Fi หลุดแล้วกลับมา, มีคนไปปิดการแชร์) จะ**กู้คืนให้เองอัตโนมัติ** พร้อมแจ้งผ่าน notification

### สลับภาษา

กดปุ่ม **🌐 TH / EN** เพื่อสลับหน้าจอ ไทย ↔ อังกฤษ (จำค่าไว้ใน config.json)

## การทำงานหลังรีสตาร์ท Windows

เมื่อกด "ตั้งค่าให้ทำงานอัตโนมัติหลังรีสตาร์ท" โปรแกรมจะ:

1. บันทึกค่าต้นทาง/ปลายทางลง `config.json`
2. ตั้งบริการ **SharedAccess (ICS)** ให้เริ่มอัตโนมัติ
3. สร้าง **Scheduled Task ชื่อ `ShareMyInternet-AutoApply`** รันตอน log on (โหมด tray, สิทธิ์สูงสุด, ถ้าพังจะรีสตาร์ทตัวเอง 3 ครั้ง)
4. Tray ที่รันอยู่จะ**เฝ้าระวังต่อเนื่อง** — เห็นว่าการแชร์หาย/เครือข่ายเปลี่ยนเมื่อไหร่จะกู้คืนให้เอง ผลลัพธ์เขียนลง `apply.log`

> ตอน log on จะเห็นหน้าต่างดำกระพริบแวบเดียว — เป็นพฤติกรรมปกติของ Task Scheduler

## ข้อควรรู้ / ข้อจำกัด

- **ต้นทาง (Public) ได้ 1 การ์ด** แต่ **ปลายทาง (Private) เลือกได้หลายการ์ด** — ข้อกำหนดของ Windows ICS
- การ์ดปลายทางจะถูก ICS ตั้ง IP เป็น `192.168.137.1` และปล่อย DHCP ช่วง `192.168.137.x` — อุปกรณ์ปลายทางควรตั้งรับ IP อัตโนมัติ
- เมื่อกด **หยุดแชร์ทั้งหมด** โปรแกรมจะจำสถานะ IP เดิมของการ์ดปลายทางตอนเริ่มแชร์ (เก็บใน `config.json` → `ipBackup`) แล้ว**คืนค่า DHCP/IP เดิมให้เอง**
- **แชร์ออกทาง Wi-Fi ให้เครื่องอื่นเชื่อมไร้สาย ไม่ได้ด้วยวิธีนี้** — ใช้ฟีเจอร์ *Mobile hotspot* ของ Windows แทน
- **Windows 11 ซ่อนไอคอน tray ใหม่ไว้ในช่อง "ซ่อนไอคอน"** (ลูกศรข้างนาฬิกา) — กดลูกศร หรือปักหมุดไอคอนนี้ไว้ที่ taskbar
- **กดหยุดแชร์แล้วโปรแกรมจะถามว่าจะลบ Scheduled Task ด้วยหรือไม่** — ตอบ "ใช่" เพื่อปิดโหมดอัตโนมัติ (หลังรีสตาร์ทจะไม่แชร์เอง) หรือ "ไม่" เพื่อเก็บโหมดอัตโนมัติไว้
- **เปิดโปรแกรมซ้ำจะไม่เกิดหน้าต่างที่สอง** — โปรแกรมจะเปิดหน้าต่างของตัวที่รันอยู่ให้แทน
- **การ์ดปลายทางที่ตั้ง IP ตายตัวไว้** — โปรแกรมจะถามยืนยันก่อน เพราะ ICS จะเปลี่ยน IP เป็น `192.168.137.1` (คืนค่าเดิมให้เมื่อกดหยุด ถ้ามีข้อมูลสำรอง)
- ต้องรันแบบ admin เสมอ (โปรแกรมขอสิทธิ์เองอัตโนมัติ)

## แก้ปัญหาเมื่อใช้งานไม่ได้

- **เปิด cmd แล้วรัน:** `powershell -NoProfile -ExecutionPolicy Bypass -File "Share-My-Internet.ps1" -ConsoleCheck`
  จะแสดงสถานะการ์ด/อินเตอร์เน็ต/ICS/บริการ/task ทั้งหมด เอาไว้วินิจฉัย
- **หลังรีสตาร์ทไม่แชร์เอง** — เปิดดู `apply.log` (มีปุ่ม "เปิดไฟล์ log" ในโปรแกรมด้วย)
- **เปิดโปรแกรมแล้วพัง** — ดูไฟล์ `gui-crash.log`
- **บริการ ICS ถูกปิดโดยนโยบายเครือข่าย** — `sc config SharedAccess start= auto`
- **แอนติไวรัสบล็อกสคริปต์ PowerShell** — เพิ่มโฟลเดอร์นี้เป็นข้อยกเว้น

## ถอนการติดตั้ง

1. เปิดโปรแกรม → "■ หยุดแชร์ทั้งหมด" (โปรแกรมคืนค่า DHCP ให้เอง) → "ยกเลิกอัตโนมัติ" (ลบ task)
2. คลิกขวาที่ไอคอน tray → "ออกจากโปรแกรม"
3. ลบโฟลเดอร์นี้ + shortcut บนหน้าจอ (โปรแกรมไม่ติดตั้งอะไรลงระบบนอกจาก Scheduled Task ที่ยกเลิกแล้ว)

## License / สัญญาอนุญาต

[MIT](LICENSE) — ใช้งาน แก้ไข และแจกจ่ายได้อย่างเสรี
