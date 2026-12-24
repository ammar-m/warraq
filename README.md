<p align="center">
  <img src="docs/logo.png" width="128" alt="شعار ورّاق">
</p>

<h1 align="center">ورّاق · Warraq</h1>

<p align="center">
  أدوات PDF للماك بواجهة عربية. كل شيء يصير على جهازك، بدون رفع ملفاتك لأي موقع.
</p>

<p align="center" dir="ltr">
  <sub>A free, offline PDF toolbox for macOS with an Arabic interface. <a href="#english">English below</a>.</sub>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
  <img src="https://img.shields.io/badge/UI-Arabic%20(RTL)-orange" alt="Arabic right-to-left interface">
</p>

| الرئيسية | الدمج | حذف الصفحات |
|---|---|---|
| ![الرئيسية](docs/screens/1-home.png) | ![الدمج](docs/screens/2-merge.png) | ![حذف الصفحات](docs/screens/3-pages.png) |

| التقسيم | التقدّم | نتيجة الضغط |
|---|---|---|
| ![التقسيم](docs/screens/4-split.png) | ![التقدّم](docs/screens/5-working.png) | ![نتيجة الضغط](docs/screens/6-done.png) |

## ليش ورّاق؟

- **خصوصية:** ملفاتك ما تطلع من جهازك. التطبيق ما يتصل بالإنترنت أبداً.
- **عربي أولاً:** واجهة من اليمين لليسار، وتعامل صحيح مع أسماء الملفات والنصوص العربية.
- **آمن على ملفاتك:** الملف الأصلي ما ينلمس. كل أداة تكتب ملفاً جديداً بجانبه، وما تكتب فوق ملف موجود.
- **خفيف:** ملف التحميل 12 ميجا فقط.
- **مجاني ومفتوح المصدر** برخصة MIT.

## الأدوات

| الأداة | وش تسوي | الناتج |
|---|---|---|
| ضغط | تصغّر الصور داخل الملف بأربع قوى (200 / 150 / 100 / 72 dpi)، أو تحدد **أقصى حجم** (مثل 1 م.ب) والتطبيق يختار أفضل جودة توصل له. فيه خيار تحويل الصور لرمادي. النص يبقى نصاً | `الاسم-مضغوط.pdf` |
| دمج | تجمع عدة ملفات بالترتيب اللي تختاره | `الاسم-مدموج.pdf` |
| تقسيم | كل صفحة ملف، أو كل عدة صفحات، أو نطاقات تكتبها مثل `1-3, 5, 8-10` | مجلد `الاسم-تقسيم` |
| حذف صفحات | تختار الصفحات من مصغّراتها لحذفها أو تدويرها | `الاسم-معدّل.pdf` |
| من Word إلى PDF | وكذلك PowerPoint وExcel | `الاسم.pdf` |
| من PDF إلى Word | نص قابل للتعديل | `الاسم.docx` |
| من صور إلى PDF | JPG وPNG وHEIC وغيرها، كل صورة صفحة | `الاسم.pdf` |
| من PDF إلى صور | صورة JPG لكل صفحة (100 / 150 / 300 dpi) | مجلد `الاسم-صور` |

## التثبيت

فيه طريقتان. الأولى للاستخدام العادي، والثانية لمن يبغى يبني من المصدر.

### 1. النسخة الجاهزة (DMG)

للماكات بمعالج Apple Silicon (M1 وما بعده) ونظام macOS 14 أو أحدث. فيها كل شيء، وما تحتاج بايثون ولا Xcode.

1. نزّل `Warraq-…-arm64.dmg` من [صفحة الإصدارات](https://github.com/ammar-m/warraq/releases/latest) (حوالي 12 ميجا).
2. افتحه واسحب `Warraq` إلى مجلد التطبيقات.
3. التطبيق غير موقّع بحساب مطوّر أبل، فالماك يمنع فتحه أول مرة. اسمح له بهذا الأمر في الطرفية (مرة واحدة فقط):

```bash
xattr -dr com.apple.quarantine /Applications/Warraq.app
```

بعدها يفتح مثل أي تطبيق. الأمر يشيل علامة «منزّل من الإنترنت» عن التطبيق فقط، وما يغيّر شيئاً في إعدادات الأمان عندك.

### 2. البناء من المصدر

يحتاج Xcode (فيه مترجم Swift). البناء أمر واحد ويأخذ حوالي دقيقة.

```bash
git clone https://github.com/ammar-m/warraq.git
```

```bash
cd warraq
```

ثم اختر واحداً من الاثنين:

**نسخة مستقلة** (37 ميجا): تنزّل بايثون خاصاً بالتطبيق وتضعه داخله، فيشتغل على أي ماك Apple Silicon:

```bash
./build.sh --standalone
```

**نسخة صغيرة** (4 ميجا): تستخدم بايثون الموجود على جهازك، فتحتاج مكتبة Pillow (`/usr/bin/python3 -m pip install --user pillow`) وتشتغل على جهازك فقط:

```bash
./build.sh
```

في الحالتين يطلع لك `Warraq.app` في نفس المجلد. ولو حبيت تسوي ملف DMG من النسخة المستقلة:

```bash
./tools/make_dmg.sh
```

### إضافة اختيارية

[LibreOffice](https://www.libreoffice.org) المجاني، لأداتي التحويل من وإلى Word فقط. باقي الأدوات الست تشتغل بدونه.

## الاستخدام

افتح التطبيق ثم اختر الأداة واسحب ملفاتك، أو اسحب الملفات أول ثم اختر الأداة (الأدوات اللي ما تناسب نوع الملف تبهت). من شاشة النتيجة تقدر تظهر الملف في Finder أو تسحبه مباشرة لأي مكان.

إذا كان اسم الناتج موجوداً يضاف له رقم (`-2`).

## حدود لازم تعرفها

- **النسخة الجاهزة لمعالجات Apple Silicon فقط** حالياً. على ماك Intel ابنِ النسخة الصغيرة من المصدر.
- **غير موقّع من أبل:** لذلك يحتاج أمر السماح مرة واحدة بعد التحميل (مذكور في التثبيت).
- **أداتا Word تحتاجان LibreOffice** مثبّتاً، لأن حجمه كبير وما ينحط داخل التطبيق.
- **PDF إلى Word** يطلّع النص قابلاً للتعديل لكن داخل مربعات نصية، والجداول والتنسيق المعقّد قد تتغيّر. الملفات الممسوحة ضوئياً (صور) ما يطلع منها نص.
- **الضغط** يترك كما هو: صور CMYK، صور الأبيض والأسود (1-bit)، JPEG 2000، JBIG2، CCITT.
- **أقصى حجم** قد لا يتحقق إذا كان الملف كثير الصفحات أو أغلبه نصوص وخطوط. وقتها يحفظ التطبيق أصغر نسخة وصل لها ويقول لك.
- الملف المحمي بكلمة سر ما تشتغل عليه الأدوات.
- الواجهة بالعربية فقط حالياً.

## كيف يشتغل

- **الواجهة** بـ Swift (SwiftUI): النافذة والشاشات والحركات ومصغّرات الصفحات، وكذلك تحويل PDF إلى صور (عبر PDFKit).
- **المحرك** ببايثون ([pypdf](https://github.com/py-pdf/pypdf) و[Pillow](https://python-pillow.org)): باقي الأدوات. الواجهة تشغّله في الخلفية وتقرأ منه التقدّم سطراً سطراً بصيغة JSON.
- **بايثون المضمّن** في النسخة المستقلة يأتي من [python-build-standalone](https://github.com/astral-sh/python-build-standalone)، ويُتحقق من بصمته (SHA-256) قبل استخدامه، ثم يُحذف منه كل ما لا يحتاجه المحرك فينزل من 77 إلى 35 ميجا.
- **التحويل من وإلى Word** يشغّل LibreOffice بدون نافذة وبمجلد إعدادات مستقل، فما يتعارض مع نسخة مفتوحة عندك.

| الملف | وظيفته |
|---|---|
| `app/App.swift` | نقطة البداية، النافذة، فتح الملفات من Finder، وصور المعاينة |
| `app/Model.swift` | تعريف الأدوات، حالة التطبيق، وتشغيل المحرك |
| `app/Screens.swift` | الشاشات: الرئيسية، إعداد كل أداة، التقدّم، النتيجة |
| `app/Theme.swift` | الألوان والأزرار والمكوّنات المشتركة |
| `src/engine.py` | مدخل المحرك: أمر فرعي لكل أداة |
| `src/pdf_compress.py` | ضغط الصور |
| `src/pdf_pages.py` | الدمج والتقسيم وحذف/تدوير الصفحات |
| `src/pdf_office.py` | التحويل عبر LibreOffice |
| `src/pdf_images.py` | الصور إلى PDF |
| `tools/make_icon.py` | يرسم الشعار وأيقونة التطبيق |
| `tools/bundle_python.sh` | ينزّل بايثون الخاص ويتحقق منه ويثبّت فيه المكتبات |
| `tools/prune_python.py` | يحذف من بايثون المضمّن ما لا يحتاجه المحرك |
| `tools/make_dmg.sh` | يصنع ملف DMG من النسخة المستقلة |
| `build.sh` | يبني `Warraq.app` (صغيراً، أو مستقلاً بـ `--standalone`) |
| `tests/` | فحص لكل جزء من المحرك |

## للمطوّرين

بعد أي تعديل أعد البناء بـ `./build.sh`، ثم شغّل الفحوص:

```bash
/usr/bin/python3 -B tests/test_compress.py
```

```bash
/usr/bin/python3 -B tests/test_pages.py
```

```bash
/usr/bin/python3 -B tests/test_images.py
```

```bash
/usr/bin/python3 -B tests/test_office.py
```

للتأكد من أي بايثون يستخدمه التطبيق وأن مكتباته تشتغل:

```bash
./Warraq.app/Contents/MacOS/Warraq --engine-info
```

صور لكل الشاشات (فاتح وداكن) بدون فتح التطبيق، لمراجعة التصميم:

```bash
./Warraq.app/Contents/MacOS/Warraq --snapshot /tmp/warraq-screens
```

المحرك يشتغل لوحده من الطرفية كذلك:

```bash
/usr/bin/python3 src/engine.py merge a.pdf b.pdf
```

```bash
/usr/bin/python3 src/pdf_compress.py --level medium a.pdf
```

```bash
/usr/bin/python3 src/pdf_compress.py --target-kb 1024 --gray a.pdf
```

## المساهمة

المساهمات مرحّب بها: افتح Issue لأي مشكلة أو اقتراح، أو أرسل Pull Request. أفكار مفتوحة لمن يحب يشارك:

- نسخة جاهزة لماكات Intel (سكربت التضمين يدعم Apple Silicon فقط حالياً).
- توقيع التطبيق وتوثيقه عند أبل حتى يفتح بدون أمر السماح.
- إعادة ترتيب الصفحات بالسحب.
- حماية الملف بكلمة سر وإزالتها.
- استخراج النص من الملفات الممسوحة ضوئياً (OCR).
- واجهة إنجليزية.

## الرخصة

[MIT](LICENSE). استخدمه وعدّله ووزّعه بحرّية.

---

<a name="english"></a>

## English

**Warraq** (ورّاق, the old Arabic word for someone who works with paper and books) is a small offline PDF toolbox for macOS with a right-to-left Arabic interface. Nothing is uploaded anywhere, and the original file is never modified: every tool writes a new file next to it.

**Tools:** compress (downscale and re-encode images at four levels, or fit a maximum file size by picking the best quality that fits, with optional grayscale; text stays text), merge, split (per page, every N pages, or typed ranges), delete or rotate pages from a thumbnail grid, Word/PowerPoint/Excel to PDF, PDF to Word, images to PDF, PDF to images.

**Install:** download the DMG from the [releases page](https://github.com/ammar-m/warraq/releases/latest) (Apple Silicon, macOS 14+, about 12 MB) and drag Warraq to Applications. It carries its own Python, so nothing else is required. The app is not signed with an Apple developer account, so allow it once with `xattr -dr com.apple.quarantine /Applications/Warraq.app`. LibreOffice is optional and only needed for the two Word conversions.

**Build from source:** needs Xcode. `./build.sh --standalone` downloads a checksum-verified private Python, prunes it and packs it into the app (37 MB, runs on any Apple Silicon Mac); `./tools/make_dmg.sh` then makes the disk image. Plain `./build.sh` makes a 4 MB app that uses the system Python and needs Pillow installed for it.

**How it works:** a SwiftUI front end runs a small Python engine (`src/engine.py`, built on pypdf and Pillow) as a subprocess and reads JSON progress lines from it. PDF to images is done natively with PDFKit, and the Word conversions run LibreOffice headless.

**Known limits:** PDF to Word puts the text in text boxes and complex layouts may change; CMYK, 1-bit, JPEG 2000, JBIG2 and CCITT images are left untouched by the compressor; password-protected files are not supported; the interface is Arabic only for now.

Contributions are welcome. Licensed under [MIT](LICENSE).
