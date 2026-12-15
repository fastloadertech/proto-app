# Nutrition tracking (Milestone 4)

## Data flow

Home → Nutrition → `NutritionController` → `NutritionStore` (Sembast). Foods, meals, water, recipes, saved meals and dated goal changes have separate local records. Native storage is in the app documents directory; web uses IndexedDB. The diary works without a login and does not call a nutrition sync API. IDs are UUIDs; meal and water records preserve UTC creation time plus the selected local diary date. Meal items snapshot the selected food, quantity, source and per-100-unit nutrient data, so later food edits do not silently change past totals.

Food quantity is measured in grams or millilitres matching each food's basis. A cup, bowl or piece is offered only when that food has an explicit conversion to grams or millilitres. Recipes sum their ingredient quantities and divide by the saved number of servings. Diary entries from recipes retain their ingredient records and provenance. Unknown nutrients remain unknown when any included item lacks that nutrient; empty days show zero. Calorie remaining is the user-defined target minus logged intake, with no exercise deduction or prescribed target.

Users can navigate dates, set dated goals, add/edit/delete meals and water, save meals, create/edit/delete recipes, and manage custom foods and favourites. The quick water control adds 250 ml; custom amounts and entry edits are separate. There is no default calorie or macro prescription.

## Food data decisions

**Open Food Facts** supplies explicit online food search and barcode lookup. The app displays contributor provenance and never labels the data as verified by Proto. It keeps missing label values empty. Search runs only when the user taps Search because the provider [limits search requests to 10 per minute per IP](https://openfoodfacts.github.io/documentation/docs/Product-Opener/api/). Product data is [ODbL with attribution and share-alike requirements](https://support.openfoodfacts.org/help/en-gb/12-api-data-reuse/94-are-there-conditions-to-use-the-api); the product UI attributes it. Review obligations before combining it into a production shared database. The provider has [Indian products](https://blog.openfoodfacts.org/en/news/open-food-facts-india-database-reaches-10k-product-milestone), but completeness for a given barcode or nutrient is not guaranteed. Unknown barcodes can be entered from the package label. Browser lookup also depends on provider CORS and network availability.

The offline Indian/international list contains **names only**, including idli, dosa, sambar, dal, roti, paneer, eggs and other common foods. It carries no invented nutrient table. Users may enter per-100-g or per-100-ml label values. The Indian Food Composition Tables were reviewed as a candidate, but no redistribution permission was established for bundling the data. [USDA FoodData Central](https://fdc.nal.usda.gov/api-guide/) is public-domain/CC0, requests attribution and needs a private API key. This milestone uses it only on the development backend for exact-name AI composition matches; it is not in the Flutter bundle. Its coverage of Indian mixed dishes is limited. A missing or ambiguous match stays unknown.

## Barcode and photographs

`mobile_scanner` opens the camera on supported Android, iOS and web environments. A typed-barcode path works when camera access is unavailable. `image_picker` takes or selects a photograph. The app accepts JPEG, PNG or WebP magic bytes and at most 2 MB, asks for explicit consent before upload, and keeps the photo only in memory for the review screen. No original photo is stored in the diary or written to a backend file. Camera permission is requested by the capture flow; Android declares CAMERA, and iOS includes camera and photo library usage text. Web cameras generally need a secure context and browser permission.

The AI flow is disabled unless `PROTO_AI_DEV_URL` points to a configured development backend. The user enters a separate development access token at runtime. The Flutter app never contains the OpenAI or USDA keys. The backend's `POST /api/v1/nutrition/recognize` is disabled by default and in production; when enabled, it accepts loopback requests only, checks a 32+ character token, permits five requests per hour per process, validates bytes/type/size and keeps no photo file. The vision provider proposes up to eight visible foods, ingredients, uncertain portion sizes and confidence. A separate USDA provider attempts exact composition matches and leaves unmatched nutrients null. Every suggested food, quantity and nutrient is editable, and each item requires review before the diary save. The result is always marked estimated. The OpenAI request uses `store: false`; provider-side retention follows provider policy.

For local backend setup, put the following **only** in an ignored `proto_backend/.env`, alongside the usual backend configuration:

```text
NODE_ENV=development
PROTO_AI_DEV_ENABLED=true
PROTO_AI_DEV_TOKEN=<random token of at least 32 characters>
OPENAI_API_KEY=<private provider key>
OPENAI_VISION_MODEL=<vision-capable Responses API model>
USDA_FDC_API_KEY=<private USDA key>
PROTO_CORS_ORIGINS=http://localhost:<Flutter web port>
```

Run Flutter with `--dart-define=PROTO_AI_DEV_URL=http://localhost:3201` for local web testing. The token is entered in the photo screen and is not stored. Localhost-only protection means a physical mobile device cannot reach this development endpoint; a production design needs real authentication, user-scoped quotas, abuse controls, and an explicit privacy review before it can be exposed. No real provider call has been verified without configured credentials.

## Dependencies and platform setup

Existing `http`, `sembast`, `sembast_web`, `path_provider`, and `uuid` are reused. Added `mobile_scanner` for camera barcode detection and `image_picker` for camera/gallery selection. Android adds CAMERA. iOS adds `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`. Web needs no native permission configuration and always offers typed barcode entry. The backend uses built-in `fetch` and the existing NestJS/Express stack; no new backend package is added.

## Known limits and device checks

Nutrition values are only as accurate as user labels or community submissions. Portions in photographs cannot be measured precisely; hidden ingredients and cooking oil can be missed. A low-confidence or composition-unmatched result is clearly flagged for clarification. Offline food names have no nutrient values. Local records are not encrypted at rest, and there is no export, bulk deletion, account ownership or sync. Browser storage can be cleared. Before production use, add protected storage, deletion/export, licensed Indian composition coverage, provider monitoring, and real user authentication for AI.

Physical-device checks still required: camera permission denial/revocation; Android and iOS barcode focus and duplicate scans; gallery/camera image return after app suspension; browser secure-context scanning; Indian packaged barcode coverage; actual OpenAI and USDA responses; app restart and timezone/date changes. Automated tests cover calculation, missing values, persistence, barcode parsing, image validation, uncertain AI parsing and backend safeguards.
