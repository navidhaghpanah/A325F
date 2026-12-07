# Kali NetHunter Kernel for Samsung Galaxy A32 4G (SM-A325F)
**هسته کالی نتهانتر برای سامسونگ گلکسی A32 4G (مدل SM-A325F)**

[![Build NetHunter Kernel](https://github.com/navidhaghpanah/A325F/actions/workflows/build-kernel.yml/badge.svg)](https://github.com/navidhaghpanah/A325F/actions/workflows/build-kernel.yml)
[![Target SoC](https://img.shields.io/badge/SoC-MediaTek%20Helio%20G80%20(MT6769)-blue.svg)]()
[![Kernel Version](https://img.shields.io/badge/Kernel-Linux%204.14.x%20arm64-green.svg)]()
[![Kali NetHunter](https://img.shields.io/badge/Kali-NetHunter%20Ready-red.svg)](https://www.kali.org/docs/nethunter/)

---

## 📌 معرفی پروژه (Project Overview)

این مخزن شامل تمام اسکریپت‌ها، پچ‌ها (Patches)، پیکربندی‌های کرنل (Defconfig Fragments) و فایل‌های بسته‌بندی **AnyKernel3** جهت بیلد (Compile) کرنل رسمی **Kali NetHunter** برای گوشی **Samsung Galaxy A32 4G (SM-A325F)** بر پایه اسناد و منابع رسمی سامسونگ و پروژه Kali NetHunter است.

### 📱 مشخصات سخت‌افزاری (Device Specifications)
* **Model:** Samsung Galaxy A32 4G (SM-A325F / SM-A325M)
* **Codename:** `a32` / `k69v1_64_titan_marmot`
* **SoC:** MediaTek Helio G80 (MT6769V / MT6768)
* **Architecture:** ARM64 (`aarch64`)
* **Kernel Baseline:** Linux 4.14.x
* **Android Support:** One UI 4.x (Android 12), One UI 5.x (Android 13), AOSP/GSI (Android 13, 14, 15)

---

## ⚡ قابلیت‌های فعال شده نتهانتر (NetHunter Features)

1. **تزریق پکت و حالت مانیتور (Wi-Fi Monitor Mode & Packet Injection):**
   * پشتیبانی کامل از `mac80211` و `cfg80211` با اعمال پچ رسمی تزریق فریم خام نتهانتر.
   * درایور کارت‌های شبکه بی‌سیم USB اکسترنال:
     * **Atheros:** AR9271 / TP-Link TL-WN722N v1 (`ath9k_htc`), `carl9170`
     * **Realtek:** RTL8812AU (AC1200 / Alfa AWUS036ACH), RTL8187L, RTL8192CU, RTL8188EU
     * **Ralink / MediaTek:** RT2800USB, RT3070, RT5370, MT7601U
     * **ZyDAS:** ZD1211RW

2. **حملات USB HID (BadUSB & DuckHunter):**
   * فعال‌سازی درایور `CONFIG_USB_CONFIGFS_F_HID` برای اجرای اسکریپت‌های HID Keyboard/Mouse injection از طریق برنامه NetHunter.

3. **شبیه‌سازی CD-ROM / درایو اکسترنال (DriveDroid):**
   * پشتیبانی کامل از `CONFIG_USB_CONFIGFS_MASS_STORAGE` جهت بوت سیستم‌ها از طریق گوشی.

4. **شبکه و ابزارهای مانیتورینگ:**
   * ماژول‌های TUN/TAP، فایروال Netfilter پیشرفته، ARP Spoofing، Iptables کامل برای ابزارهای شنود و Man-in-the-Middle.

5. **بلوتوث اکسترنال (Bluetooth Attacks):**
   * پشته بلوتوث لینوکس (`CONFIG_BT_RFCOMM`, `CONFIG_BT_HCIBTUSB`) جهت استفاده از دانگل‌های بلوتوث اکسترنال برای ابزارهای Spooftooph و بلوتوث آودیتینگ.

6. **مدیریت روت و SELinux:**
   * حالت Permissive برای رفع محدودیت‌های امنیتی پیش‌فرض اندروید جهت اجرای بی دردسر Chroot نتهانتر.
   * ادغام اختیاری **KernelSU-Next** (بدون نیاز به دستکاری Ramdisk).

---

## 📂 ساختار مخزن (Repository Structure)

```text
a325f/
├── .github/
│   └── workflows/
│       └── build-kernel.yml      # اکشن بیلد خودکار در سرورهای ابری گیتهاب
├── anykernel3/
│   └── anykernel.sh              # تمپلیت فلش خودکار در ریکاوری TWRP برای A325F
├── configs/
│   ├── nethunter.config          # تمام فلگ‌های اختصاصی مورد نیاز نتهانتر
│   └── ksu.config                # کانفیگ روت یکپارچه KernelSU
├── patches/
│   ├── 0001-mac80211-injection.patch  # پچ مانیتورینگ و اینجکشن وای‌فای
│   ├── 0002-hid-gadget.patch          # پچ پورت کیبورد USB مجازی BadUSB
│   └── 0003-selinux-permissive.patch  # پچ SELinux Permissive
├── scripts/
│   ├── setup_environment.sh      # دانلود پکیج‌ها و تولچین‌های Clang و GCC
│   ├── apply_patches.sh          # اعمال خودکار پچ‌ها روی سورس کرنل
│   ├── merge_configs.sh          # ادغام کانفیگ‌های نتهانتر با defconfig پایه
│   ├── package_anykernel.sh      # ساخت فایل زیپ قابل فلش AnyKernel3
│   └── build.sh                  # اسکریپت اصلی بیلد کرنل و ماژول‌ها
└── README.md                     # راهنمای کامل فارسی و انگلیسی
```

---

## 🛠 روش‌های بیلد کرنل (Compilation Methods)

### روش ۱: بیلد ابری رایگان با GitHub Actions (سریع‌ترین و بدون نیاز به سخت‌افزار قوی)
اگر نمی‌خواهید ۲۰ تا ۳۰ گیگابایت تولچین و سورس کد روی کامپیوتر دانلود کنید:
1. این ریپازیتوری را روی اکانت گیتهاب خود پوش (Push) یا فورک (Fork) کنید.
2. به تب **Actions** در ریپازیتوری گیتهاب بروید.
3. در منوی سمت چپ روی **Build Kali NetHunter Kernel for Galaxy A32 (SM-A325F)** کلیک کنید.
4. دکمه **Run workflow** را بزنید.
5. پس از پایان بیلد (حدود ۱۰ تا ۱۵ دقیقه)، فایل زیپ خروجی (`NetHunter-Kernel-A325F.zip`) آماده دانلود در بخش **Artifacts** خواهد بود.

---

### روش ۲: بیلد محلی روی اوبونتو / دبیان / WSL (Local Compilation)

#### ۱. دریافت سورس کد رسمی سامسونگ
طبق مستندات رسمی سامسونگ:
1. وارد سایت [Samsung Open Source (OSRC)](https://opensource.samsung.com) شوید.
2. عبارت `SM-A325F` را جستجو کنید.
3. فایل آرشیو آخرین نسخه مربوط به فریمور گوشی خود (مثلاً One UI 5 / Android 13) را دانلود کنید.
4. فایل فشرده کرنل (`Kernel.tar.gz`) را در پوشه `kernel` داخل پروژه اکسترکت کنید:
   ```bash
   tar -xvf Kernel.tar.gz -C kernel/
   ```

*(اختیاری: می‌توانید از درخت آماده کامیونیتی استفاده کنید):*
```bash
git clone --depth=1 https://github.com/realahnet/android_kernel_samsung_a32 kernel
```

#### ۲. آماده‌سازی تولچین و نیازمندی‌ها
اسکریپت زیر به طور خودکار وابستگی‌های سیستمی و تولچین رسمی گوگل AOSP Clang و GCC 4.9 cross-compilers را دانلود می‌کند:
```bash
chmod +x scripts/*.sh
./scripts/setup_environment.sh
```

#### ۳. اجرای فرآیند کامپایل و پکیج‌بندی
با اجرای دستور زیر، پچ‌ها اعمال شده، کانفیگ نتهانتر اضافه می‌شود و ایمیج کرنل کامپایل شده و در قالب یک فایل ZIP برای TWRP ذخیره می‌گردد:
```bash
./scripts/build.sh
```
خروجی در مسیر `releases/NetHunter-Kernel-A325F-YYYYMMDD.zip` ساخته می‌شود.

---

## 📲 نحوه فلش و راه‌اندازی روی گوشی (Flashing Guide)

### پیش‌نیازها:
1. آنلاک بودن بوت‌لودر (Bootloader Unlocked).
2. نصب بودن ریکاوری کاستوم مانند **TWRP** مخصوص سامسونگ A325F.
3. داشتن بکاپ از پارتیشن `boot` فعلی در TWRP.

### مراحل نصب:
1. فایل زیپ `NetHunter-Kernel-A325F-*.zip` را به حافظه گوشی یا فلش OTG منتقل کنید.
2. گوشی را به حالت ریکاوری **TWRP** ببرید (`Vol Up + Power`).
3. گزینه **Install** را انتخاب کرده و فایل زیپ کرنل را فلش کنید.
4. گوشی را ریبوت کنید (**Reboot System**).
5. برنامه [NetHunter Store](https://store.nethunter.com/) را نصب کرده و برنامه‌های **Kali NetHunter App**، **NetHunter Terminal** و **Chroot** را نصب نمایید.

### تست کارت شبکه Wi-Fi در نتهانتر:
کارت شبکه خود را با تبدیل OTG به گوشی متصل کنید و در ترمینال نتهانتر وارد کنید:
```bash
lsusb
ip link
# بررسی حالت مانیتور:
airmon-ng start wlan1
airodump-ng wlan1mon
```

---

## 🚀 راهنمای ساخت ریپازیتوری روی گیتهاب خودتان (Pushing to GitHub)

برای آپلود کردن این پروژه در حساب گیت‌هاب خود:

1. وارد سایت [GitHub.com](https://github.com/new) شوید و یک ریپازیتوری جدید به نام `a325f` بسازید (گزینه Public یا Private به انتخاب خودتان).
2. در سیستم خود دستورات زیر را وارد کنید:
   ```bash
   cd a325f
   git init
   git add .
   git commit -m "Initial commit: Kali NetHunter kernel build environment for Samsung Galaxy A32 (SM-A325F)"
   git branch -M main
   git remote add origin https://github.com/YOUR_USERNAME/a325f.git
   git push -u origin main
   ```

---

## ⚖️ سلب مسئولیت (Disclaimer & License)

این پروژه تحت قوانین گواهینامه عمومی گنو (GNU General Public License v2.0) منتشر شده است. استفاده از قابلیت‌های نفوذ و پنتستینگ فقط و فقط برای مقاصد آموزشی، تست‌های امنیتی مجاز و پژوهش‌های آکادمیک است. هرگونه استفاده غیرمجاز بر عهده کاربر می‌باشد.
