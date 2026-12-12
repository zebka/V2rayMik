<div dir="rtl">

# V2rayMik

گیت‌وی **sing-box** و **Xray** برای میکروتیک (RouterOS)؛ فقط با یک کانتینر و یک پنل مدیریت تحت وب روی شبکه داخلی، بدون نیاز به Winbox برای تغییر کانفیگ یا سرور.

[![build](https://github.com/zebka/V2rayMik/actions/workflows/build.yml/badge.svg)](https://github.com/zebka/V2rayMik/actions/workflows/build.yml)
[![Docker Hub](https://img.shields.io/docker/pulls/azebka/v2raymik)](https://hub.docker.com/r/azebka/v2raymik)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![English](https://img.shields.io/badge/readme-english-0a7)](README.md)

![مسیر بسته: دستگاه شبکه داخلی → RouterOS → کانتینر v2raymik → سرور شما → اینترنت؛ ترافیک انتخاب‌شده به جدول mik-tunnel می‌رود و هنگام قطعی تانل مسدود می‌شود](docs/images/overview.jpg)

## نصب سریع

**برای شروع وارد ابزار Setup Generator شوید: <https://zebka.github.io/V2rayMik/>**

۱. صفحه بالا را باز کنید، محدوده تانل مورد نظرتان (`lan`، `list`، `all` یا `manual`) و تنظیمات دیسک و رجیستری را انتخاب کنید.
۲. دستورات ساخته‌شده را کپی و در ترمینال میکروتیک (RouterOS Terminal) اجرا کنید.
۳. در مرورگر یکی از دستگاه‌های داخل شبکه (LAN)، آدرس <span dir="ltr">`http://<router>:8081/`</span> را باز کنید، لینک سابسکریپشن یا کانفیگ خود را وارد کنید، دکمه **Test** را بزنید و سپس روی **Connect** کلیک کنید.

ابزار Setup Generator تمام دستورات <span dir="ltr">`:global`</span> را در مرورگر خودتان می‌سازد و هیچ اطلاعاتی به هیچ سروری ارسال نمی‌شود. برای آپدیت به نسخه‌های جدیدتر هم کافی است همین دستورات ایمپورت را دوباره اجرا کنید.

**پیش‌نیازها:** میکروتیک با RouterOS نسخه `7.24` به بالا همراه با پکیج **container**، یک حافظه جانبی (فلش/دیسک اکسترنال) و یک کانفیگ یا لینک سابسکریپشن آماده.

## محدوده تانل (Scope)

| حالت (Scope) | ترافیک عبوری از تانل | ترافیک مدیریتی روتر |
| --- | --- | --- |
| `lan` (پیشنهادی) | تمام کلاینت‌های شبکه داخلی (LAN)، همراه با هدایت DNS به داخل تانل | در جدول اصلی (`main`) باقی می‌ماند |
| `list` | فقط آی‌پی‌های لیست `mik-clients` (قابل ویرایش در لحظه داخل Winbox) | در جدول اصلی (`main`) باقی می‌ماند |
| `all` | ترافیک شبکه داخلی و ترافیک خروجی خود روتر (رفتار پیش‌فرض نسخه <span dir="ltr">`1.3.x`</span>) | از تانل عبور می‌کند |
| `manual` | هیچ رولی به‌طور خودکار ساخته نمی‌شود؛ قوانین را خودتان می‌نویسید | دست‌نخورده باقی می‌ماند |

## حذف کامل (Uninstall)

برای حذف کامل، مقدار `MikMode` را روی `uninstall` بگذارید و اسکریپت را دوباره ایمپورت کنید. با این کار کانتینر، اینترفیس `veth`، جدول مسیریابی، روت‌ها و رول‌های ساخته‌شده پاک می‌شوند و `MikMode` هم ریست می‌شود تا در صورت نیاز بتوانید در همان ترمینال دوباره نصب جدید را انجام دهید:

<div dir="ltr">

```rsc
:global MikMode "uninstall"
/import file-name=v2raymik.rsc
```

</div>

## سخت‌افزارهای پشتیبانی‌شده

این پروژه برای **ARM64 (armv8)** و **AMD64 (x86_64)** ساخته شده است. بیلدهای **ARMv7** و **ARMv5** (پردازندهٔ EN7562CT) فعلاً فقط به‌صورت آزمایشی وجود دارند. دستگاه‌هایی که واقعاً تست کرده‌ایم با ✅ مشخص‌اند.

| معماری | دستگاه‌های میکروتیک | وضعیت |
| --- | --- | --- |
| **ARMv8 (arm64)** | ✅ hAP ax3، ✅ L009UiGS، Chateau ax، RB5009، CCR2004، CCR2116، ⚠️ hAP ax2، ⚠️ cAP ax، ⚠️ wAP ax | **پشتیبانی می‌شود** — ایمیج منتشرشده |
| **ARMv7 (arm32v7)** | hAP ac2، hAP ac3، RB450Gx4، RB3011، RB4011، ⚠️ hAP ax lite، ⚠️ Audience، ⚠️ wAP ac، ⚠️ cAP ac | آزمایشی — ایمیج تست از شاخهٔ `port/armv5` |
| **ARMv5 (armel، ‏EN7562CT)** | ✅ hAP ax S، ‏hEX Refresh، ‏hEX S (2025) | آزمایشی — فقط ایمیج تست؛ اولین تست روی سخت‌افزار واقعی انجام شده (نصب، پنل و تونل Xray روی لینک سیم‌کارتی؛ نودهای REALITY با sing-box خطا دادند) — [بنچمارک‌ها](docs/benchmarks.md) |

⚠️ یعنی اسلات توسعهٔ USB/microSD ندارد. این مدل‌ها چون حافظهٔ جانبی نمی‌گیرند برای این پروژه مناسب نیستند، حتی اگر معماری پردازنده‌شان با ایمیج جور باشد.

CHR (x86_64) ردیف جدا ندارد: روی CHR 7.25.2 (Hyper-V) سرتاسری تست شده — نصب، پنل و تونل با دانلود پنل تا 124 Mbps؛ اعداد کامل در [بنچمارک‌ها](docs/benchmarks.md).

## نسخه‌ها و پروتکل‌ها

| هسته (Core) | نسخه | پروتکل‌ها |
| --- | --- | --- |
| sing-box | `1.14.4` | VLESS، VMess، Trojan، Shadowsocks، Hysteria2، TUIC، AnyTLS |
| Xray | `26.11.9` | VLESS، VMess، Trojan (برای لینک‌هایی که به <span dir="ltr">`xhttp`/`splithttp`</span> یا <span dir="ltr">`encryption=…`</span> در VLESS نیاز دارند) |

**پروتکل‌های انتقال (Transports):** TCP، WebSocket، gRPC و HTTPUpgrade؛ همچنین <span dir="ltr">`xhttp`/`splithttp`</span> از طریق Xray اجرا می‌شوند. **TLS** و **REALITY** روی هر دو هسته پشتیبانی می‌شوند.

در هر لحظه یک کانفیگ فعال است و پنل به‌صورت خودکار بر اساس نوع لینک، هسته مناسب را انتخاب می‌کند. نسخه‌های جدول بالا همان مواردی هستند که در انتشار فعلی ([`build.yml`](.github/workflows/build.yml)) فیکس شده‌اند؛ جزئیات اینکه هر لینک دقیقاً با کدام هسته اجرا می‌شود در [مستندات معماری](docs/architecture.md) توضیح داده شده است.

## مستندات

- [نصب، آپدیت، نصب دستی ایمیج (Side-load)، میرورها و بازگشت به نسخه قبل](docs/install.md)
- [پنل تحت وب (LAN): سابسکریپشن، تست و تغییر کانفیگ](docs/panel.md)
- [مسیر بسته‌ها و نحوه کار هسته‌ها](docs/architecture.md)
- [عیب‌یابی و رفع مشکلات رایج](docs/troubleshooting.md)

## لایسنس

این پروژه با لایسنس **MIT** منتشر شده است.

</div>
