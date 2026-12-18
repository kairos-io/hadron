# 📦 Image size history

Uncompressed rootfs size (sum of regular files, amd64) of each shipped
`:main` image, recorded once per merge. The CSV (`size-history.csv`) is the
source of truth; this page and the chart are regenerated from it by
`.github/scripts/size-history.sh`.

![image size history](./size-history.svg)

## Most recent 20 merges

| date | sha | hadron | hadron-cloud | hadron-trusted | hadron-cloud-trusted |
|---|---|--:|--:|--:|--:|
| 2026-12-18 | [`d069fc2e8b97`](https://github.com/kairos-io/hadron/commit/d069fc2e8b9772f3248fdfe9011eedcc827638dc) | 223MB (-526KB) | 117MB (-526KB) | 193MB (-526KB) | 87MB (-526KB) |
| 2026-12-18 | [`b5565fc4115a`](https://github.com/kairos-io/hadron/commit/b5565fc4115adb102b8a1908e2684f2e1a0b5c2a) | 223MB (+412KB) | 117MB (+419KB) | 194MB (+412KB) | 88MB (+419KB) |
| 2026-12-18 | [`7aa8d65b83ef`](https://github.com/kairos-io/hadron/commit/7aa8d65b83efe3e5a4eda6dfe1f230866ca2654a) | 223MB (+26B) | 117MB (+0B) | 193MB (+23B) | 87MB (-1B) |
| 2026-12-18 | [`5755ee5a8d39`](https://github.com/kairos-io/hadron/commit/5755ee5a8d39fcee21363cf5e6c37561f2545b32) | 223MB (-2B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-18 | [`a6f7c08b0887`](https://github.com/kairos-io/hadron/commit/a6f7c08b08872b8ef0a06042f9f73656fdb0b6a1) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-17 | [`ad939f1f6a89`](https://github.com/kairos-io/hadron/commit/ad939f1f6a895cfd0eb6977527a707db989b64c2) | 223MB (-20KB) | 117MB (-1.6KB) | 193MB (-21KB) | 87MB (-2.0KB) |
| 2026-12-16 | [`63f7b6fc37b8`](https://github.com/kairos-io/hadron/commit/63f7b6fc37b8565fb4c88c3d66634e2e8919c711) [`v0.8.2`](https://github.com/kairos-io/hadron/releases/tag/v0.8.2) | 223MB (+4B) | 117MB (+0B) | 193MB (+0B) | 87MB (-1B) |
| 2026-12-16 | [`44f712b36109`](https://github.com/kairos-io/hadron/commit/44f712b36109afc189598c3164a74dc304d4d782) | 223MB (-3B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-14 | [`e5f12007537d`](https://github.com/kairos-io/hadron/commit/e5f12007537d2a3d140d32911c0d4467badbda94) | 223MB (-1B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-14 | [`6d81de1bc0aa`](https://github.com/kairos-io/hadron/commit/6d81de1bc0aa4dee672cfd92fa77ef0181406d7a) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-11 | [`979b6ad72bbd`](https://github.com/kairos-io/hadron/commit/979b6ad72bbd98cb67bf4ed5ea6c1f77bff37d57) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-11 | [`c0cd8c40d739`](https://github.com/kairos-io/hadron/commit/c0cd8c40d739d64685bc5930a8255ad805bc44d9) | 223MB (+660B) | 117MB (+660B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-10 | [`71f69488e19a`](https://github.com/kairos-io/hadron/commit/71f69488e19a195332cb63bcf4b23c9a1c35af73) | 223MB (+17KB) | 117MB (+17KB) | 193MB (+17KB) | 87MB (+17KB) |
| 2026-12-09 | [`387a220a6215`](https://github.com/kairos-io/hadron/commit/387a220a621556ca896e906ee3e2878b03929241) [`v0.8.1`](https://github.com/kairos-io/hadron/releases/tag/v0.8.1) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-09 | [`9c227457d38e`](https://github.com/kairos-io/hadron/commit/9c227457d38eede81185f14ceac8a59bb4810cc3) | 223MB (-2.2KB) | 117MB (+7.4KB) | 193MB (-2.2KB) | 87MB (+7.4KB) |
| 2026-12-09 | [`931b01816427`](https://github.com/kairos-io/hadron/commit/931b0181642702f1356b1a71373bdbe2ec9f5b11) | 223MB (+14B) | 117MB (+4.1KB) | 193MB (+16B) | 87MB (+4.1KB) |
| 2026-12-09 | [`6865dddcd892`](https://github.com/kairos-io/hadron/commit/6865dddcd8928d75b1e371fd5acf7af07ee91e82) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-04 | [`9c74827c6c51`](https://github.com/kairos-io/hadron/commit/9c74827c6c518fbf284065a4c1b7b3544658f48d) [`v0.8.0`](https://github.com/kairos-io/hadron/releases/tag/v0.8.0) | 223MB (+8.3KB) | 117MB (+8.3KB) | 193MB (+8.3KB) | 87MB (+8.3KB) |
| 2026-12-04 | [`80ffc85b6692`](https://github.com/kairos-io/hadron/commit/80ffc85b669228116424614799d2954bfe4f2524) | 223MB (+4.1KB) | 117MB (+4.1KB) | 193MB (+4.1KB) | 87MB (+4.1KB) |
| 2026-12-04 | [`b82d40926e12`](https://github.com/kairos-io/hadron/commit/b82d40926e12f152d3babcedfcee5fb37d3f08ea) | 223MB (+2B) | 117MB (+0B) | 193MB (+1B) | 87MB (+0B) |

