# 📦 Image size history

Uncompressed rootfs size (sum of regular files, amd64) of each shipped
`:main` image, recorded once per merge. The CSV (`size-history.csv`) is the
source of truth; this page and the chart are regenerated from it by
`.github/scripts/size-history.sh`.

![image size history](./size-history.svg)

## Most recent 20 merges

| date | sha | hadron | hadron-cloud | hadron-trusted | hadron-cloud-trusted |
|---|---|--:|--:|--:|--:|
| 2026-12-29 | [`ea1a2eea76cf`](https://github.com/kairos-io/hadron/commit/ea1a2eea76cfb2233173984d6fa0eaa90af4bd73) | 224MB (+489KB) | 117MB (+489KB) | 195MB (+489KB) | 88MB (+489KB) |
| 2026-12-29 | [`bf46d4c69d18`](https://github.com/kairos-io/hadron/commit/bf46d4c69d18de1b5f996edbf5c818f810071197) | 224MB (+0B) | 117MB (+1B) | 194MB (+0B) | 87MB (+1B) |
| 2026-12-29 | [`10e8b0bcfbe0`](https://github.com/kairos-io/hadron/commit/10e8b0bcfbe077b725e5f25ab2fb1bb0d5973344) | 224MB (+0B) | 117MB (+0B) | 194MB (+0B) | 87MB (+0B) |
| 2026-12-24 | [`93e1721ffeba`](https://github.com/kairos-io/hadron/commit/93e1721ffebae782649b4ce6fd9ea78adc62aedf) [`v0.9.2`](https://github.com/kairos-io/hadron/releases/tag/v0.9.2) | 224MB (+13KB) | 117MB (+13KB) | 194MB (+13KB) | 87MB (+13KB) |
| 2026-12-24 | [`6f5636353122`](https://github.com/kairos-io/hadron/commit/6f56363531226ecb11222dd3a40e3ee479742bd3) | 224MB (+811B) | 117MB (+812B) | 194MB (+0B) | 87MB (+1B) |
| 2026-12-23 | [`8b6a371a3796`](https://github.com/kairos-io/hadron/commit/8b6a371a3796fdc51812f1f998149b7cc96801cc) [`v0.9.1`](https://github.com/kairos-io/hadron/releases/tag/v0.9.1) | 224MB (+0B) | 117MB (+0B) | 194MB (+0B) | 87MB (+0B) |
| 2026-12-23 | [`9b22cddbfd9c`](https://github.com/kairos-io/hadron/commit/9b22cddbfd9c48529e8d5182a2a380bac934d461) | 224MB (+777B) | 117MB (+745B) | 194MB (+32B) | 87MB (-1B) |
| 2026-12-23 | [`dc5f232c047f`](https://github.com/kairos-io/hadron/commit/dc5f232c047fcfd723e4965f5426c9328e865761) | 224MB (+0B) | 117MB (+0B) | 194MB (+0B) | 87MB (+0B) |
| 2026-12-22 | [`3796c09b0677`](https://github.com/kairos-io/hadron/commit/3796c09b067734db7e384ec33667c7bb29747f3d) | 224MB (+1.1MB) | 117MB (+146KB) | 194MB (+1.1MB) | 87MB (+146KB) |
| 2026-12-21 | [`8397a5a1b814`](https://github.com/kairos-io/hadron/commit/8397a5a1b8147d911ef7abba3f8a00bee77d0790) | 223MB (-1B) | 117MB (+0B) | 193MB (+1B) | 87MB (+3B) |
| 2026-12-21 | [`9de33b45872c`](https://github.com/kairos-io/hadron/commit/9de33b45872cd978debddbf2a1c1e6dfb782a698) | 223MB (+0B) | 117MB (+2B) | 193MB (-1B) | 87MB (-3B) |
| 2026-12-19 | [`390a16a4d94e`](https://github.com/kairos-io/hadron/commit/390a16a4d94e8864d80b84bdc130d68874051193) [`v0.9.0`](https://github.com/kairos-io/hadron/releases/tag/v0.9.0) | 223MB (+0B) | 117MB (-1B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-19 | [`98f1973ff214`](https://github.com/kairos-io/hadron/commit/98f1973ff2143c9048110d7d1225c7ec29279f9a) | 223MB (+0B) | 117MB (-1B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-18 | [`d069fc2e8b97`](https://github.com/kairos-io/hadron/commit/d069fc2e8b9772f3248fdfe9011eedcc827638dc) | 223MB (-526KB) | 117MB (-526KB) | 193MB (-526KB) | 87MB (-526KB) |
| 2026-12-18 | [`b5565fc4115a`](https://github.com/kairos-io/hadron/commit/b5565fc4115adb102b8a1908e2684f2e1a0b5c2a) | 223MB (+412KB) | 117MB (+419KB) | 194MB (+412KB) | 88MB (+419KB) |
| 2026-12-18 | [`7aa8d65b83ef`](https://github.com/kairos-io/hadron/commit/7aa8d65b83efe3e5a4eda6dfe1f230866ca2654a) | 223MB (+26B) | 117MB (+0B) | 193MB (+23B) | 87MB (-1B) |
| 2026-12-18 | [`5755ee5a8d39`](https://github.com/kairos-io/hadron/commit/5755ee5a8d39fcee21363cf5e6c37561f2545b32) | 223MB (-2B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-18 | [`a6f7c08b0887`](https://github.com/kairos-io/hadron/commit/a6f7c08b08872b8ef0a06042f9f73656fdb0b6a1) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-17 | [`ad939f1f6a89`](https://github.com/kairos-io/hadron/commit/ad939f1f6a895cfd0eb6977527a707db989b64c2) | 223MB (-20KB) | 117MB (-1.6KB) | 193MB (-21KB) | 87MB (-2.0KB) |
| 2026-12-16 | [`63f7b6fc37b8`](https://github.com/kairos-io/hadron/commit/63f7b6fc37b8565fb4c88c3d66634e2e8919c711) [`v0.8.2`](https://github.com/kairos-io/hadron/releases/tag/v0.8.2) | 223MB (+4B) | 117MB (+0B) | 193MB (+0B) | 87MB (-1B) |

