# Changelog

## [0.1.12](https://github.com/duyet/shott/compare/v0.1.11...v0.1.12) (2026-12-03)


### Features

* **analytics:** report how an edit ends, how long it took and what failed ([43ecee6](https://github.com/duyet/shott/commit/43ecee60558a20c6933fa404143ebe6162503eea))
* **editor:** hide private details on open, add Redact style and tune pixelate ([769ba52](https://github.com/duyet/shott/commit/769ba5223e506410517477565c53b1d5c75eb6a8))
* **redact:** put style, color and strength behind one options button ([2df1918](https://github.com/duyet/shott/commit/2df19187325178023c7075e44286c28ff5b89a99))
* **settings:** let Copy also save to Photos or keep the editor open ([2ac12f7](https://github.com/duyet/shott/commit/2ac12f72d8651ab6ee99532f2a3f9b3e2fdca204))
* **site:** retitle for screenshot editor search, add sitemap and robots ([6198537](https://github.com/duyet/shott/commit/6198537672d96b6e67df055361ea8ac3a581559e))


### Bug Fixes

* **a11y:** read the editor's messages out and let VoiceOver close the tool coach ([aa94e2a](https://github.com/duyet/shott/commit/aa94e2a013256b1489d4d98c998abd7fb822543b))
* **editor:** give the Backdrop tool a symbol that shows a backdrop ([57bc415](https://github.com/duyet/shott/commit/57bc41513a7dc9984d54d263e939dcd0ba5ee0f0))
* **editor:** hold Share until private details are hidden ([7b90b46](https://github.com/duyet/shott/commit/7b90b465923e3ca85efb9ec24babf075853da5b2))
* **editor:** keep an edit on every way out of the editor ([ed82325](https://github.com/duyet/shott/commit/ed82325e25cf27861621cea7896aa2eca74695fc))
* **editor:** make auto-hide safe before export and catch more details ([595d251](https://github.com/duyet/shott/commit/595d251cb60f101278b32f54b2f889a147c6a800))
* **editor:** show the first-run hint after the auto-hide notice ([4a3f2be](https://github.com/duyet/shott/commit/4a3f2beda3e82521ea64b88e35e95fb3d797b202))
* get the App Store listing ready to submit ([d3b1c2f](https://github.com/duyet/shott/commit/d3b1c2fb6924a0a161f0bc579e513b2b6d8b72b6))
* **home:** hide the Paste card when the clipboard has no image ([387eef6](https://github.com/duyet/shott/commit/387eef6b995451f89e5ff1cc47e58d7b4546db82))
* **icon:** bring back the flat corner icon ([ecbaa73](https://github.com/duyet/shott/commit/ecbaa7302e0ed593307a8ca5cccd27032f425e54))
* **redact:** keep a light blur at the soft end of the strength slider ([4335a81](https://github.com/duyet/shott/commit/4335a81ed7c75dce893948215f91b0dffda3165b))
* **redact:** show blurred text as one smooth band per line ([d556999](https://github.com/duyet/shott/commit/d556999e68106f52327f5089b801c91a635a3552))
* **render:** hold one render to 48 megapixels ([18335a7](https://github.com/duyet/shott/commit/18335a75f8a243460dcf0a1a136bc0db992d87ad))


### Performance

* **render:** burn redactions in once per edit, not once per render ([585b47b](https://github.com/duyet/shott/commit/585b47b719e47dcb7564d909b8bb93fc1f9bf828))

## [0.1.11](https://github.com/duyet/shott/compare/v0.1.10...v0.1.11) (2026-12-03)


### Features

* **editor:** set blur strength and color, and smear text sideways ([f1e23b4](https://github.com/duyet/shott/commit/f1e23b44b94c472b103c16f683c15ec8dadc61dc))


### Bug Fixes

* **editor:** keep the picked box when Hide closes ([26836dc](https://github.com/duyet/shott/commit/26836dcd352feb01050de4d9a4ffba43bea5ec9f))
* **render:** turn the shot inside the pixel buffer ([49b55e6](https://github.com/duyet/shott/commit/49b55e642ab6b3237eb9e895e668e014886af02d))

## [0.1.10](https://github.com/duyet/shott/compare/v0.1.9...v0.1.10) (2026-12-02)


### Features

* **redact:** hide blurred text under a soft bar and erase with the ground color ([6b225b0](https://github.com/duyet/shott/commit/6b225b0025368d1ebed798cf1bb6b7d667ae0c7a))


### Bug Fixes

* **redact:** fit the box bar on screen with the color dot ([fbafa6d](https://github.com/duyet/shott/commit/fbafa6d9f425ce830aa091ab309fa8e345b14b9a))


### Performance

* **redact:** tint bars with integer weights, corner math only at the ends ([5aa1cee](https://github.com/duyet/shott/commit/5aa1cee5aaf7200481af8219d37eb7740c9bd074))

## [0.1.9](https://github.com/duyet/shott/compare/v0.1.8...v0.1.9) (2026-12-02)


### Features

* **action:** share one App Group between the app and Edit in Shott ([4549460](https://github.com/duyet/shott/commit/45494604e4edab8a42de80b267aac5640f3e5c5a))
* **analytics:** anonymous usage and crash reports with an opt-out ([080b3bd](https://github.com/duyet/shott/commit/080b3bdc71de3d5b2249d7b3a1b8bd14be2add9e))
* **backdrop:** drag the screenshot to move it on the backdrop ([84983e3](https://github.com/duyet/shott/commit/84983e3cc816d1e83bb0ba09ebd89204f391ad74))
* **backdrop:** pick your own photo as the backdrop and remember it ([c2593ca](https://github.com/duyet/shott/commit/c2593ca00c401a19b95cf88b75d10e3d622cc7be))
* **editor:** add and delete a box from the toolbar ([b93c32a](https://github.com/duyet/shott/commit/b93c32ae5c563425f8446dfd0009deb5b2f328c4))
* **editor:** hide text or area, with the bar next to the box ([2fc70b4](https://github.com/duyet/shott/commit/2fc70b4622142ec89a434cd99c06763cd26ca1ed))
* **editor:** jump between recent edits from a stack button ([69dd879](https://github.com/duyet/shott/commit/69dd879e87e7259fb3ee1e45739349c328971765))
* **home:** preview the latest screenshot and mute Paste without an image ([04ff57f](https://github.com/duyet/shott/commit/04ff57f3e3dcb4955b4d9f2c676fc3009a9cd5aa))
* **home:** put Paste first, then Photos and Files, with Recent as a grid ([2277243](https://github.com/duyet/shott/commit/2277243c38bbf4b88d99498501bf218e380446af))
* **home:** show the latest screenshot as a small card on its tile ([17c89ef](https://github.com/duyet/shott/commit/17c89ef14803e40948242bac8003854249861325))
* **site:** match the app's pastel cards, line-art doodles and dark mode ([b73026a](https://github.com/duyet/shott/commit/b73026a7d33ff539128b76477ec5c36ff3c53ae7))
* **site:** match the app's pastel look and current features ([6803da3](https://github.com/duyet/shott/commit/6803da3293f6598d6da1ef18c7e23724832a9421))
* **store:** remove the Pro tier, every feature is open ([477466f](https://github.com/duyet/shott/commit/477466f7b329b90376974102f11bb0023bedc6b7))


### Bug Fixes

* **action:** show the Shott mark for Edit in Shott in the share sheet ([043a54f](https://github.com/duyet/shott/commit/043a54fe854d9906b222740f4a9496667dced3e4))
* **editor:** compile analytics keys off the main actor, wrap long lines ([825d97d](https://github.com/duyet/shott/commit/825d97d2f5b15a419742d785b2189854a0e95b1e))
* **editor:** keep the canvas id on the image so the box bar keeps its own ids ([3526e7d](https://github.com/duyet/shott/commit/3526e7d7546131751d07f5928928c3d1a95c51a9))
* **home:** keep the Paste line art clear of its title ([012ce01](https://github.com/duyet/shott/commit/012ce01a4e4ac4bbece50ba7ce8e85188cef0fb9))
* **home:** open the UI test fixture as a SourceImage ([1cbfbe0](https://github.com/duyet/shott/commit/1cbfbe0f90fc44b597ee8689bc2c0f21a71d3708))
* **privacy:** ask before sending usage and declare it in both manifests ([5dc1cff](https://github.com/duyet/shott/commit/5dc1cff978769a8a931f22ea56a51c5a48967aa1))
* **shared:** mark shared defaults nonisolated and apply swift-format ([55b0ed1](https://github.com/duyet/shott/commit/55b0ed1b7a97d3ed0c7f05499b8a8b7f96fee410))


### Performance

* **redact:** blur boxes with vImage ([4bb229d](https://github.com/duyet/shott/commit/4bb229d26142c033cffc052b09f48ae560c3e4ad))

## [0.1.8](https://github.com/duyet/shott/compare/v0.1.7...v0.1.8) (2026-12-02)


### Bug Fixes

* **ci:** archive unsigned and sign at export ([f329916](https://github.com/duyet/shott/commit/f3299168586419e75f9877bc41c201039c9871b6))

## [0.1.7](https://github.com/duyet/shott/compare/v0.1.6...v0.1.7) (2026-12-02)


### Bug Fixes

* **editor:** keep the share extension inside its memory budget ([4c098cb](https://github.com/duyet/shott/commit/4c098cb1807ae090eaf0b709ad2eea480d623f81))

## [0.1.6](https://github.com/duyet/shott/compare/v0.1.5...v0.1.6) (2026-12-02)


### Features

* **editor:** pastel editor, drag-to-redact with Blur, full editor in the share sheet ([4e45eb3](https://github.com/duyet/shott/commit/4e45eb3afb15d7c26da38ec65c82f0e05617067f))


### Bug Fixes

* **editor:** float the redaction bar above the tool bar ([24f22c8](https://github.com/duyet/shott/commit/24f22c8eb7c93571b7e62139fce8aa6d68fc9995))

## [0.1.5](https://github.com/duyet/shott/compare/v0.1.4...v0.1.5) (2026-12-01)


### Features

* **design:** line art and target mockups for the pastel redesign ([58d6254](https://github.com/duyet/shott/commit/58d625414e6465dbe8f05b6bc9b23c87fc275d55))
* **icon:** new pastel app icon with dark and tinted appearances ([2dbf137](https://github.com/duyet/shott/commit/2dbf137ac5700465e00eb2213b7b17e0e7821a85))
* **icon:** switch to the flat corner icon ([db47e71](https://github.com/duyet/shott/commit/db47e71fdb60d047f327d2cdcafe57a17f84895f))
* **kit:** pixelate, erase, text hide, OCR and QR ([e7d4d1c](https://github.com/duyet/shott/commit/e7d4d1c7e92cd5ab62bc0ad47c3d2447e3133836))
* **kit:** store recent edits ([cdf7a63](https://github.com/duyet/shott/commit/cdf7a63d525f05e6351efe0b8c549ec4215e2a9d))
* **site:** add the landing, privacy, and support pages on GitHub Pages ([d1646eb](https://github.com/duyet/shott/commit/d1646eb0d0f45128241e6e83314056fe477849d8))
* **site:** host the site on Cloudflare Workers at shott.duyet.net ([f9389ce](https://github.com/duyet/shott/commit/f9389ce12c5dd8945997255477c7798da320a50a))
* **site:** rebuild marketing site with shadcn/ui ([a204817](https://github.com/duyet/shott/commit/a2048179db32d1cde66b7b7a8730507e5499f6d3))
* **site:** redo the site in the Apple developer style with real screenshots ([a2ecb22](https://github.com/duyet/shott/commit/a2ecb22bf3c566f40a87e673679db13b1d9bbdd0))
* **ui:** Home as pastel entry tiles with line art ([4a9f722](https://github.com/duyet/shott/commit/4a9f7226a4384faee6c80229c2d9320c92de5537))
* **ui:** pastel Home, compact system-style editor, Recent, Redact and Text ([87f0813](https://github.com/duyet/shott/commit/87f0813c7ffd129dd8a98c5df0a020bcd614f997))


### Bug Fixes

* **app:** ship iPhone only with privacy manifests and honest Pro copy ([39c048a](https://github.com/duyet/shott/commit/39c048a98ffd20ff4871d5330358f554076c4fb3))
* **site:** tidy feature grid and enlarge hero screenshots ([11a16ec](https://github.com/duyet/shott/commit/11a16ec9ac062643ab59955dbd11d3a41ae72c50))


### Chores

* keep releases on the 0.1.x line ([140033f](https://github.com/duyet/shott/commit/140033f10a8b3da850aad2db3d4f923249aaa3f0))
* release 1.0.0 as the App Store launch version ([50e325c](https://github.com/duyet/shott/commit/50e325cbf210e2384f62780b2816e9c587fccc8a))

## [0.1.4](https://github.com/duyet/shott/compare/v0.1.3...v0.1.4) (2026-12-01)


### Features

* **store:** gate Pro backdrops in the editor and add Settings ([cfb44ba](https://github.com/duyet/shott/commit/cfb44ba18b0f13b286be75242feb1a896b44fdea))
* **store:** Shott Pro one-time purchase ([a816593](https://github.com/duyet/shott/commit/a8165939cb0f7eec909d30d95815f277b4e4dba8))
* **ui:** open a photo or a file from Home ([9d9d551](https://github.com/duyet/shott/commit/9d9d5512e3664a3867d3d12000527ca472ad6099))


### Bug Fixes

* **store:** serialize entitlement refreshes and poll in StoreKit tests ([28f479e](https://github.com/duyet/shott/commit/28f479e45b8dabb1e3e6814eebcdffb0fa1250e2))

## [0.1.3](https://github.com/duyet/shott/compare/v0.1.2...v0.1.3) (2026-12-01)


### Features

* **ui:** home, editor, backdrop panel, crop and export ([355824b](https://github.com/duyet/shott/commit/355824bdbeaa90a9d1d559d4b92a892011a6b3a8))

## [0.1.2](https://github.com/duyet/shott/compare/v0.1.1...v0.1.2) (2026-12-01)


### Features

* **kit:** add layout, renderer, history, backdrop and presets ([6883b26](https://github.com/duyet/shott/commit/6883b2656492271ffbffa6cb3b85c583649b052d))

## [0.1.1](https://github.com/duyet/shott/compare/v0.1.0...v0.1.1) (2026-12-01)


### Features

* **app:** add Edit in Shott App Intent and shortcut ([f7bbee4](https://github.com/duyet/shott/commit/f7bbee4118adb09f9427fefd27f091ed2c3f646e))
* **app:** add Edit in Shott share sheet action extension ([60324d5](https://github.com/duyet/shott/commit/60324d5f9e2500f6c922f9d7d6e3c5a97581d1bc))
* **app:** add latest screenshot loader with Photos access handling ([4a100b2](https://github.com/duyet/shott/commit/4a100b23d7f06485cce13f64b08c504bb92ce056))
* **app:** scaffold Shott app, CI, release-please and TestFlight ([ea998ed](https://github.com/duyet/shott/commit/ea998ed016bee1f690e2a845a06f0f2ca22bf92e))
* **kit:** add core document types ([4365036](https://github.com/duyet/shott/commit/4365036dcf27a5eda2425f7db179cf8b357661ef))
* **kit:** store text-hide word boxes on the redaction ([e5ba457](https://github.com/duyet/shott/commit/e5ba45782d0245527c87520b0e587a27b527f701))
* **ui:** generated wallpapers and app icon ([0120d74](https://github.com/duyet/shott/commit/0120d74d3ce39e510f7a1d4044b76085791e2d22))
