# 📦 Image size history

Uncompressed rootfs size (sum of regular files, amd64) of each shipped
`:main` image, recorded once per merge. The CSV (`size-history.csv`) is the
source of truth; this page and the chart are regenerated from it by
`.github/scripts/size-history.sh`.

![image size history](./size-history.svg)

## Most recent 20 merges

| date | sha | hadron | hadron-cloud | hadron-trusted | hadron-cloud-trusted |
|---|---|--:|--:|--:|--:|
| 2026-12-11 | [`c0cd8c40d739`](https://github.com/kairos-io/hadron/commit/c0cd8c40d739d64685bc5930a8255ad805bc44d9) | 223MB (+660B) | 117MB (+660B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-10 | [`71f69488e19a`](https://github.com/kairos-io/hadron/commit/71f69488e19a195332cb63bcf4b23c9a1c35af73) | 223MB (+17KB) | 117MB (+17KB) | 193MB (+17KB) | 87MB (+17KB) |
| 2026-12-09 | [`387a220a6215`](https://github.com/kairos-io/hadron/commit/387a220a621556ca896e906ee3e2878b03929241) [`v0.8.1`](https://github.com/kairos-io/hadron/releases/tag/v0.8.1) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-09 | [`9c227457d38e`](https://github.com/kairos-io/hadron/commit/9c227457d38eede81185f14ceac8a59bb4810cc3) | 223MB (-2.2KB) | 117MB (+7.4KB) | 193MB (-2.2KB) | 87MB (+7.4KB) |
| 2026-12-09 | [`931b01816427`](https://github.com/kairos-io/hadron/commit/931b0181642702f1356b1a71373bdbe2ec9f5b11) | 223MB (+14B) | 117MB (+4.1KB) | 193MB (+16B) | 87MB (+4.1KB) |
| 2026-12-09 | [`6865dddcd892`](https://github.com/kairos-io/hadron/commit/6865dddcd8928d75b1e371fd5acf7af07ee91e82) | 223MB (+0B) | 117MB (+0B) | 193MB (+0B) | 87MB (+0B) |
| 2026-12-04 | [`9c74827c6c51`](https://github.com/kairos-io/hadron/commit/9c74827c6c518fbf284065a4c1b7b3544658f48d) [`v0.8.0`](https://github.com/kairos-io/hadron/releases/tag/v0.8.0) | 223MB (+8.3KB) | 117MB (+8.3KB) | 193MB (+8.3KB) | 87MB (+8.3KB) |
| 2026-12-04 | [`80ffc85b6692`](https://github.com/kairos-io/hadron/commit/80ffc85b669228116424614799d2954bfe4f2524) | 223MB (+4.1KB) | 117MB (+4.1KB) | 193MB (+4.1KB) | 87MB (+4.1KB) |
| 2026-12-04 | [`b82d40926e12`](https://github.com/kairos-io/hadron/commit/b82d40926e12f152d3babcedfcee5fb37d3f08ea) | 223MB (+2B) | 117MB (+0B) | 193MB (+1B) | 87MB (+0B) |
| 2026-12-03 | [`79279e2f81f1`](https://github.com/kairos-io/hadron/commit/79279e2f81f1c67d389ce717caee0993eef473b6) | 223MB (-2B) | 117MB (+1B) | 193MB (+0B) | 87MB (+1B) |
| 2026-12-03 | [`f319b8403779`](https://github.com/kairos-io/hadron/commit/f319b840377915719e87a95c36d79f80325a7efb) | 223MB (+0B) | 117MB (-1B) | 193MB (+0B) | 87MB (-1B) |
| 2026-12-03 | [`85941fbc7171`](https://github.com/kairos-io/hadron/commit/85941fbc7171e418e28189c548f2616dcbff4d5a) | 223MB (+1B) | 117MB (+0B) | 193MB (-1B) | 87MB (+0B) |
| 2026-12-02 | [`f77308279c65`](https://github.com/kairos-io/hadron/commit/f77308279c6577b9b0ab5481e178cab7a4263376) | 223MB (-1B) | 117MB (+0B) | 193MB (+1B) | 87MB (+0B) |
| 2026-12-02 | [`c87275a0c7cb`](https://github.com/kairos-io/hadron/commit/c87275a0c7cbfc5a511b4512480f9964623e8f1a) | 223MB (+114B) | 117MB (+212B) | 193MB (+111B) | 87MB (+208B) |
| 2026-12-02 | [`d4e87df6cb8d`](https://github.com/kairos-io/hadron/commit/d4e87df6cb8dfc71f8c2a4f4d6305a0b9f699191) | 223MB (+0B) | 117MB (-1B) | 193MB (+1B) | 87MB (+0B) |
| 2026-12-02 | [`61e1377c4327`](https://github.com/kairos-io/hadron/commit/61e1377c432734dacf641a79d9141807a485f549) | 223MB (+0B) | 117MB (+0B) | 193MB (-1B) | 87MB (+1B) |
| 2026-12-01 | [`4c3478903784`](https://github.com/kairos-io/hadron/commit/4c3478903784f94701d7e64c917992e0b675335e) | 223MB (+0B) | 117MB (+0B) | 193MB (+1B) | 87MB (-1B) |
| 2026-12-01 | [`cb3f015c9cad`](https://github.com/kairos-io/hadron/commit/cb3f015c9cad374517d3b8b4bb35c674bd5473bd) | 223MB (+0B) | 117MB (-1B) | 193MB (-1B) | 87MB (+0B) |
| 2026-12-01 | [`0d1d68ac41b8`](https://github.com/kairos-io/hadron/commit/0d1d68ac41b8ddbf1f0424aa23b376f13004a998) | 223MB (+42KB) | 117MB (+7.3KB) | 193MB (+42KB) | 87MB (+7.3KB) |
| 2026-11-30 | [`e76204362760`](https://github.com/kairos-io/hadron/commit/e76204362760498a56f60744efc16420327cbb81) | 223MB (+0B) | 117MB (-1B) | 193MB (+0B) | 87MB (-1B) |

