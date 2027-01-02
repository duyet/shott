# Changelog

## [0.1.51](https://github.com/duyet/shott/compare/v0.1.50...v0.1.51) (2027-01-02)


### Features

* **site:** use a painted share card ([c6ffe46](https://github.com/duyet/shott/commit/c6ffe46c40fa4f1c69a012fa6f9f24c4e91a57da))


### Bug Fixes

* **editor:** read words from the view after opening an edit from Recent ([20d0c9f](https://github.com/duyet/shott/commit/20d0c9f923f00b8c23d8b05a291c5de151617ca5))
* **editor:** show the whole hidden count next to Recent and the backdrops ([7592e6f](https://github.com/duyet/shott/commit/7592e6f44bd0c069cc49b598860e79586b0e3632))
* **editor:** tap a word to hide it after opening another edit from Recent ([d6ca461](https://github.com/duyet/shott/commit/d6ca4614cfcaacc5b068383e9b593d7df70e5921))
* hide a detail under a box that is being dragged away ([33b86a6](https://github.com/duyet/shott/commit/33b86a6ba5fdf5f68c3b6abed7677c6771265132))
* **hide:** a box dragged over a detail no longer stops it being hidden ([ac887df](https://github.com/duyet/shott/commit/ac887df6df6ee101508adc92b079ca27c486f773))
* **hide:** a moved box stays hidden if you undo and redo right away ([0d36ce9](https://github.com/duyet/shott/commit/0d36ce985db6da546ddfced37cdce1545748007b))
* **hide:** a moved text box hides its whole area as soon as it moves ([dd9b3c4](https://github.com/duyet/shott/commit/dd9b3c461704952d86981be2cfa0e98aa75a4b04))
* **hide:** find API keys written with spaces and codes split in two ([7aa93a6](https://github.com/duyet/shott/commit/7aa93a6f8a3b1e06b5c9ee8dc8351a0b9d8a7808))
* **hide:** keep hidden private details when you cancel Crop ([0a26002](https://github.com/duyet/shott/commit/0a260024684efe8c0420f9559c87664aef0f8763))
* **hide:** undo no longer removes the boxes Shott added while you were dragging ([aeee529](https://github.com/duyet/shott/commit/aeee52967f5d2190f4b41e802860d9b334a138ac))
* **recent:** keep the edit as you see it after undoing a saved step ([b2d6223](https://github.com/duyet/shott/commit/b2d62239273467be47143591e0b6175d52fd058e))
* scroll the backdrop row to the selected tile on iOS 27 ([385a046](https://github.com/duyet/shott/commit/385a046aa478bd867ea0d8e5c347319910bc662c))

## [0.1.50](https://github.com/duyet/shott/compare/v0.1.49...v0.1.50) (2026-12-26)


### Bug Fixes

* **editor:** a tap on one of several screenshots opens Add ([26e67ee](https://github.com/duyet/shott/commit/26e67eed1d19c0ddf7499c53cafddd84775a8769))

## [0.1.49](https://github.com/duyet/shott/compare/v0.1.48...v0.1.49) (2026-12-25)


### Bug Fixes

* **editor:** open Hide when the box exists ([32c2b24](https://github.com/duyet/shott/commit/32c2b245f0c55e6a19bdaf43f043e84718666498))

## [0.1.48](https://github.com/duyet/shott/compare/v0.1.47...v0.1.48) (2026-12-25)


### Features

* **editor:** a tap opens the controls for what you tapped ([22185b8](https://github.com/duyet/shott/commit/22185b80b348d51a523dacc9d13b65c09e9f4678))


### Bug Fixes

* **editor:** open Hide after a drag commits the box ([59952a7](https://github.com/duyet/shott/commit/59952a708ec9c38a598ab09e8d10584c13941113))

## [0.1.47](https://github.com/duyet/shott/compare/v0.1.46...v0.1.47) (2026-12-25)


### Bug Fixes

* **editor:** read free memory as the whole number iOS returns ([056f8d8](https://github.com/duyet/shott/commit/056f8d82029a273524b9a3c4a38082e1c59f5561))
* **editor:** return the hold reach for each mark ([8e028c8](https://github.com/duyet/shott/commit/8e028c8edad674d87384be696b516a13fe1346fb))

## [0.1.46](https://github.com/duyet/shott/compare/v0.1.45...v0.1.46) (2026-12-25)


### Bug Fixes

* **editor:** a hold while a tool is open hits the mark and does not draw ([19d0729](https://github.com/duyet/shott/commit/19d072987b79cf3bc5865c3a64c84db5cf0ea741))
* **editor:** render the preview once when the canvas size settles ([e92df14](https://github.com/duyet/shott/commit/e92df142fa6508bd2491dc6f829901c74c47cd17))
* **editor:** skip the word scan in the share sheet when memory is low ([b438fe2](https://github.com/duyet/shott/commit/b438fe25d5a63cfeba535f0b97ac261e5e5bae56))
* **editor:** the no-tool hold passes canvas pixels per point ([5041d65](https://github.com/duyet/shott/commit/5041d65b0c3f7a75ce3c264265b82aed18dd47cd))
* **scripts:** pick the App Store version that already matches ([f8bb41d](https://github.com/duyet/shott/commit/f8bb41d62b87d4f62f9155cf001cb2c4b9b10360))
* **site:** refuse an ingest path that leaves PostHog ([e3ceae6](https://github.com/duyet/shott/commit/e3ceae6f6b1ab989b20d00173ef5dc3971b6ba7e))

## [0.1.45](https://github.com/duyet/shott/compare/v0.1.44...v0.1.45) (2026-12-24)


### Bug Fixes

* **editor:** attach the hold recognizer without GestureMask ([32ff4f0](https://github.com/duyet/shott/commit/32ff4f0c2901e3538bd095009fe02996468b34d9))
* **editor:** give the fitted picture its own function ([5c146e3](https://github.com/duyet/shott/commit/5c146e30444830895111567120d09ea9437df385))
* **editor:** keep a typed note above the keyboard and open a hold with a tool ([a5324b3](https://github.com/duyet/shott/commit/a5324b3cf654ba8160fbe827a2217051011ab34e))
* **editor:** return the fitted picture from its function ([561fdfe](https://github.com/duyet/shott/commit/561fdfeb4153ea61eb4366eded89889488a0c7f3))
* **editor:** split the canvas layout so it type-checks ([5be1301](https://github.com/duyet/shott/commit/5be130181bfcdb99408ebbb6fc239bcca4c27396))

## [0.1.44](https://github.com/duyet/shott/compare/v0.1.43...v0.1.44) (2026-12-24)


### Bug Fixes

* **editor:** keep the dock put when the keyboard opens ([8d69f2b](https://github.com/duyet/shott/commit/8d69f2b7026f8154855318f631b574bc82633394))
* **editor:** read the window from the view, not UIApplication ([a37e75c](https://github.com/duyet/shott/commit/a37e75c880296529a1b5e5b0649a9c22466073e7))

## [0.1.43](https://github.com/duyet/shott/compare/v0.1.42...v0.1.43) (2026-12-24)


### Features

* **editor:** follow the window when the iPad turns or resizes ([600d3de](https://github.com/duyet/shott/commit/600d3de69ce780ff58c8ab6c367d947cef6a4816))

## [0.1.42](https://github.com/duyet/shott/compare/v0.1.41...v0.1.42) (2026-12-21)


### Features

* **editor:** focus a screenshot on tap and reorder it from a hold ([b080b63](https://github.com/duyet/shott/commit/b080b63056f807b25f8326d0dd12a6c34197459b))

## [0.1.41](https://github.com/duyet/shott/compare/v0.1.40...v0.1.41) (2026-12-20)


### Bug Fixes

* **ci:** mask dotted phone numbers and refuse App Store submit ([6b5a456](https://github.com/duyet/shott/commit/6b5a4561cf3932e02661ba96cfe96eda2ccd8196))
* **editor:** keep a shortcut edit in Recent ([b39175e](https://github.com/duyet/shott/commit/b39175e2363e88598c667ea4707689e0ed4bdc21))
* **editor:** keep edits through leaving, sharing, and reopening ([8404677](https://github.com/duyet/shott/commit/8404677a38d820aec021db91d7fcac81d6a28408))
* **editor:** match mark hits to the drawn ink ([15a3b6f](https://github.com/duyet/shott/commit/15a3b6f19513fc5d44db006335d16894b4553211))
* **recents:** keep the Darwin note name Sendable ([c225366](https://github.com/duyet/shott/commit/c2253661ecf5d82f8e5d77ae67d1dbc9053c9c73))

## [0.1.40](https://github.com/duyet/shott/compare/v0.1.39...v0.1.40) (2026-12-17)


### Features

* **site:** publish pricing, docs and llms.txt ([5b2823b](https://github.com/duyet/shott/commit/5b2823b1bf833282dc421ed9042fa23c656e84ca))


### Bug Fixes

* **site:** answer Accept: text/markdown from the worker ([03ce683](https://github.com/duyet/shott/commit/03ce683b8ff8b3f36a8e0bf10ca5fa1a3dd8d9f9))

## [0.1.39](https://github.com/duyet/shott/compare/v0.1.38...v0.1.39) (2026-12-17)


### Bug Fixes

* **editor:** keep the canvas still while a screenshot is dragged ([ed4e00d](https://github.com/duyet/shott/commit/ed4e00def9be23e14af26ddde9023ab88f141b02))

## [0.1.38](https://github.com/duyet/shott/compare/v0.1.37...v0.1.38) (2026-12-16)


### Bug Fixes

* **site:** the App Store QR opens the listing ([6361d7d](https://github.com/duyet/shott/commit/6361d7df8daf65f0abc7fce49b32441bee982f50))

## [0.1.37](https://github.com/duyet/shott/compare/v0.1.36...v0.1.37) (2026-12-16)


### Features

* **editor:** one export capsule, and a drag that moves the picture ([4ca6008](https://github.com/duyet/shott/commit/4ca600838021bda34c20635d6fa2bf9e3ca6c0e8))


### Bug Fixes

* **editor:** keep equal backdrop padding when a picture moves ([ca4b2c5](https://github.com/duyet/shott/commit/ca4b2c5f062b83c741ce11e5b067c9d9fed8490c))

## [0.1.36](https://github.com/duyet/shott/compare/v0.1.35...v0.1.36) (2026-12-15)


### Features

* **editor:** one Tools button, and a dock that makes room ([d01d8a8](https://github.com/duyet/shott/commit/d01d8a8c6a2d96cf4fddedd51127376590f19643))

## [0.1.35](https://github.com/duyet/shott/compare/v0.1.34...v0.1.35) (2026-12-14)


### Bug Fixes

* **editor:** keep image handles clear of the dock and the top bar ([acbe4a2](https://github.com/duyet/shott/commit/acbe4a260b1208c17ffb09fdb910c92ea2c81e9e))
* **site:** say Shott is free in Everything included ([5746f44](https://github.com/duyet/shott/commit/5746f440a2f249dae0e1fc5c8e2a230b17c08d7e))

## [0.1.34](https://github.com/duyet/shott/compare/v0.1.33...v0.1.34) (2026-12-12)


### Features

* **design:** soft peach Copy and Paste in place of the coral capsule ([3efbfc6](https://github.com/duyet/shott/commit/3efbfc61f06f172cb98ed36feb06a6833d8b22fb))
* **editor:** resize and turn one screenshot of several with handles ([d1c2f2e](https://github.com/duyet/shott/commit/d1c2f2e1c6baf930c37d6171a49f0d4c341d2ae7))


### Bug Fixes

* **editor:** taps and drags pick the mark drawn on top ([4632996](https://github.com/duyet/shott/commit/46329969fbf18b2d3da28fb121bc68256b45a720))
* **home:** keep the system PasteButton, coral; Copy stays soft peach ([fa5853b](https://github.com/duyet/shott/commit/fa5853be02d72e4ac14efdffb085c805781870b8))

## [0.1.33](https://github.com/duyet/shott/compare/v0.1.32...v0.1.33) (2026-12-12)


### Features

* **editor:** bring a mark to the front or send it to the back ([dbd6443](https://github.com/duyet/shott/commit/dbd6443e389f49e7fa202e0cec7cbf6c83678bca))


### Bug Fixes

* **appstore:** keep a submitted banner image when its placement is replaced ([d74f508](https://github.com/duyet/shott/commit/d74f5086b191d7fb1aabbb837e7407651acc0c56))
* **editor:** add screenshots from the dock, pictures before colors, no cut scope name ([c6e7a5d](https://github.com/duyet/shott/commit/c6e7a5d34c83a565e83e4348f22a5d0dfd2b9959))
* **editor:** size the dock's tools from the dock, and scroll only a narrow row ([d06979e](https://github.com/duyet/shott/commit/d06979ecb93cfa5b6fd3c04219d7324d5678d52b))

## [0.1.32](https://github.com/duyet/shott/compare/v0.1.31...v0.1.32) (2026-12-12)


### Chores

* **release:** cut 0.1.32 for the refreshed App Store listing ([91d8e41](https://github.com/duyet/shott/commit/91d8e41c9406244a39d9d10e1bf080a79e9d9844))

## [0.1.31](https://github.com/duyet/shott/compare/v0.1.30...v0.1.31) (2026-12-10)


### Features

* **canvas:** zoom out below fit and far in, with a percent chip ([79e14c8](https://github.com/duyet/shott/commit/79e14c8c53b2db25050cf826c09bb89a2b624347))
* **editor:** top bar with one export group, Tools button and Crop as a mode ([23cc519](https://github.com/duyet/shott/commit/23cc519b2caaa9558362fa57dacd446ee2aab39d))


### Bug Fixes

* **editor:** guard the checkerboard against an empty canvas, scroll the backdrop row to the picked swatch ([eb609e3](https://github.com/duyet/shott/commit/eb609e38d739ec16bf65b17caebb1f41b09cd507))
* **redact:** erase with no surroundings fills flat gray, not the hidden mean ([8b496b1](https://github.com/duyet/shott/commit/8b496b1958eef242f96889b741ed7ddc38a79021))
* **site:** send PostHog through shott.duyet.net/ingest ([1e352b0](https://github.com/duyet/shott/commit/1e352b0ca4a9f90b5a4719f7d841341189bbc9cc))
* **skills:** read verify-shott results from the xcresult database ([28ae8a7](https://github.com/duyet/shott/commit/28ae8a7454b4aebbbd44f52db32de94cf0d7eadb))


### Refactoring

* **ui:** one button system for every control ([c2424cb](https://github.com/duyet/shott/commit/c2424cb901014bef9de78c5a96f494d1f7fb513c))

## [0.1.30](https://github.com/duyet/shott/compare/v0.1.29...v0.1.30) (2026-12-10)


### Features

* **editor:** one-thumb dock, tray and taps on the picture ([83df3f8](https://github.com/duyet/shott/commit/83df3f8d7c703c5900b136426fc79bdc99a5fd14))
* **editor:** open a menu at the finger on a hold, closes [#41](https://github.com/duyet/shott/issues/41) ([f6621ad](https://github.com/duyet/shott/commit/f6621ad084c2d253d50c60bdbd89b7b517d286e1))
* **hide:** return every word box from the open scan ([ceef104](https://github.com/duyet/shott/commit/ceef104e6b242c788ac68211c8f8120045e9433b))
* **home:** move the ways in to a dock at the bottom ([53e560e](https://github.com/duyet/shott/commit/53e560e45680c8abf4de06cb3549b971071ac708))
* **multi:** move one screenshot by itself on the backdrop, closes [#42](https://github.com/duyet/shott/issues/42) ([38eec59](https://github.com/duyet/shott/commit/38eec5965f3e119ec7182a8d9ec429a79f153ff4))


### Bug Fixes

* **editor:** attach the two-finger tap with gesture ([b15efe9](https://github.com/duyet/shott/commit/b15efe9734e6ea877494c544abb6eff41cbf7389))
* **editor:** show Text and Area in full and fit the tray rows ([dcbdce1](https://github.com/duyet/shott/commit/dcbdce1efc0801e0cc5859be8979c555d5ef4818))
* **editor:** split the canvas picture's modifier chain so it type-checks ([c314151](https://github.com/duyet/shott/commit/c314151848ee1df701a5ea172c5a843ff6180369))
* **home:** hide the dock from VoiceOver under the open editor ([0c648ae](https://github.com/duyet/shott/commit/0c648ae83ae428584b58877fe9d986ccbdcdd5dd))
* **home:** leave the dock out while the editor is open ([db04d26](https://github.com/duyet/shott/commit/db04d265307f8c2ce82987e1fa94e60a06c5fc4c))
* **multi:** split each screenshot's move element out so it type-checks ([f150a6e](https://github.com/duyet/shott/commit/f150a6eccfd029b6f85b9a7be5ccf6b3d4308bab))
* **text:** give the typed note a 44 point touch area ([6c4b776](https://github.com/duyet/shott/commit/6c4b7762cbe6f52d3d2301f6e7b7d7f019f7e234))

## [0.1.29](https://github.com/duyet/shott/compare/v0.1.28...v0.1.29) (2026-12-09)


### Bug Fixes

* **editor:** show Erase's no-tint choice as a clear "None" dot ([536413c](https://github.com/duyet/shott/commit/536413c3f9d15e4bd434f489cbe7e1d8352b9660)), closes [#17](https://github.com/duyet/shott/issues/17)

## [0.1.28](https://github.com/duyet/shott/compare/v0.1.27...v0.1.28) (2026-12-09)


### Features

* **editor:** add a More colors dot and an arrow edge color ([92c50b5](https://github.com/duyet/shott/commit/92c50b598dfa6e146a2a6c8b9cbf024ccba0060d)), closes [#37](https://github.com/duyet/shott/issues/37)


### Bug Fixes

* **editor:** keep a box on its words when the picture turns while Vision reads ([4d26360](https://github.com/duyet/shott/commit/4d26360cd1715efcc962b3c83596b2dd7f1f17b2))
* **editor:** open a new screenshot with inset 0 ([e3570d5](https://github.com/duyet/shott/commit/e3570d5489bdc87d59fc48fd8f0c3b4ee2d744d4)), closes [#38](https://github.com/duyet/shott/issues/38)
* **editor:** say when Copy could not keep the edit in Recent ([fce1bf7](https://github.com/duyet/shott/commit/fce1bf78be1c2fe6d1f8c3a22d7724f7ad32ac30))
* **editor:** step the blur strength with a tap on the picked style ([26949d0](https://github.com/duyet/shott/commit/26949d0da50872d777ebfca190177f881997a99b)), closes [#17](https://github.com/duyet/shott/issues/17)
* **tests:** use the rect's cgRect for its midpoint ([e8dbc43](https://github.com/duyet/shott/commit/e8dbc439c4c3f77a23e94f4937b892288b3937d8))


### Performance

* **render:** blur a backdrop once for every canvas, burn in only the changed box ([279f2dc](https://github.com/duyet/shott/commit/279f2dcb5b36d2976502ec16f86352a2677a8077))
* **render:** explicit Metal blur context, blur source and edge color kept ([e2254df](https://github.com/duyet/shott/commit/e2254df7f51685c9778c9ea5e0794342fddf14e2))


### Refactoring

* **editor:** one image mapping shared by the touch overlays ([0da32da](https://github.com/duyet/shott/commit/0da32da1b8955e313fcb281e0eddcf1913f8d189))

## [0.1.27](https://github.com/duyet/shott/compare/v0.1.26...v0.1.27) (2026-12-09)


### Features

* **editor:** type a note's words on the canvas, in the note itself ([00be34a](https://github.com/duyet/shott/commit/00be34aa59475e2532068923f58036d067688e5d))


### Bug Fixes

* **editor:** move a dragged mark with its outline, with no render per move ([b146804](https://github.com/duyet/shott/commit/b14680424f80ffd185aad47cf5a5e2c6060c8129))

## [0.1.26](https://github.com/duyet/shott/compare/v0.1.25...v0.1.26) (2026-12-09)


### Features

* **draw:** let lines, arrows and notes sit on the backdrop ([59626cf](https://github.com/duyet/shott/commit/59626cf23b487483c9a8bcd0d40e4adde45cbf4e))
* **editor:** give Arrow its own tool and name every tool on the bar ([a1d610a](https://github.com/duyet/shott/commit/a1d610a670eb069f7ee059e1767ae05ca1c3ff05))
* **theme:** make the dark page a warm cocoa ([8fefc5e](https://github.com/duyet/shott/commit/8fefc5e9101ebe0a1724c3d5855f08fcd9f1b5a1))


### Bug Fixes

* **editor:** drop a finished private-detail scan from the queue at once ([fa9362c](https://github.com/duyet/shott/commit/fa9362c2ed9c24dd5309d83145f11ca14d56c6a5))
* **editor:** hide whole words, settle Share, drop stale placements ([27ed06f](https://github.com/duyet/shott/commit/27ed06f5f5aa07d59e98546921e3ec2d087d2cd8))
* **editor:** keep overlays on the shown picture, zoom in every tool, light zoomed drags ([f022568](https://github.com/duyet/shott/commit/f022568b3bde53e47eecb43830a8fdc155578372))
* **editor:** let a double tap zoom without adding a note or a dot ([fa918e4](https://github.com/duyet/shott/commit/fa918e43d9de89723828cbaf97ee3eedb752bf44))
* **memory:** build the editor model once, trim the extension's memory, keep Recent geometry exact ([15db49d](https://github.com/duyet/shott/commit/15db49dc5f23d87d007a6bf5c27868f9f76004a9))


### Performance

* **assets:** ship wallpapers once, in an app-only catalog ([5c964bd](https://github.com/duyet/shott/commit/5c964bd23ed8c58a4de4e2d7598de344b40a629e))

## [0.1.25](https://github.com/duyet/shott/compare/v0.1.24...v0.1.25) (2026-12-08)


### Bug Fixes

* **privacy:** declare other diagnostic data the analytics SDKs report ([13e47ed](https://github.com/duyet/shott/commit/13e47ed260a57a88f792e9d48a8e4784da62362b))

## [0.1.24](https://github.com/duyet/shott/compare/v0.1.23...v0.1.24) (2026-12-07)


### Features

* **draw:** add free strokes to the document and the render pipeline ([b850f76](https://github.com/duyet/shott/commit/b850f7610f422b1170e7ed4490ba4b4a4da5ad22))
* **draw:** turn Arrow into Draw with pen, marker, arrow and eraser ([b52b624](https://github.com/duyet/shott/commit/b52b6241cc7a7d9b82b6a9e0b1d994c0b3f1da0a))
* **editor:** act on the active screenshot of several ([91171f2](https://github.com/duyet/shott/commit/91171f2e52c6dc3d0b09e2bd55b7169d8d988c23))
* **editor:** add, pick, order and lay out several screenshots ([e270792](https://github.com/duyet/shott/commit/e2707922fd5c613099fa1bd788b8834bf79447b3))
* **home:** open up to six photos as one edit ([76218ae](https://github.com/duyet/shott/commit/76218aec300314c3e49d757218614dc7bf10249f))
* **render:** lay several screenshots out on one backdrop ([6008377](https://github.com/duyet/shott/commit/6008377aee9419b6ed666421865739cdfc2d61fd))
* **screens:** add a Draw slide and the Draw tool to the store listing ([2f1fad7](https://github.com/duyet/shott/commit/2f1fad7259172b514db91458e9b1e443100bcc61))
* **text:** add a placeholder note to edit later ([c65945a](https://github.com/duyet/shott/commit/c65945a58f870007d6e4209447fc3c3d0ef4c730))


### Bug Fixes

* **asc:** reuse the App Review contact App Store Connect already has ([182b7f7](https://github.com/duyet/shott/commit/182b7f77bc5108db771ab2e55e61b07392990433))
* **draw:** let a hold on a line copy the words under it ([daab4e0](https://github.com/duyet/shott/commit/daab4e09bf7bb881f1460f71fc06d0fc480233d7))
* **editor:** keep boxes and scans on the right screenshot of several ([8f6b110](https://github.com/duyet/shott/commit/8f6b110ce07c36f653c5bc90f79063927518079e))
* **text:** carry on typing after the last word, and measure the note once it settles ([c5c0f9d](https://github.com/duyet/shott/commit/c5c0f9df55bed740170bac843632444c2f2ff99d))
* **text:** keep a tap on a small note from landing on its size handle ([3bd3cef](https://github.com/duyet/shott/commit/3bd3cef4d4c1545d51f0addd89ec54066a17e7c7))
* **text:** keep the placeholder out of the tap count and settle the fit ([9a9e464](https://github.com/duyet/shott/commit/9a9e46424e43e33fea7c90f275530ee66cecf944))
* **text:** size notes against the active image of several screenshots ([0e51906](https://github.com/duyet/shott/commit/0e5190675175fd93776cec98bdc4589fa1fda088))


### Refactoring

* **document:** hold the screenshot in ShotImage inside ShotDocument ([acc7f41](https://github.com/duyet/shott/commit/acc7f41a8f9976ed44c851471f03e2e6ac147419))

## [0.1.23](https://github.com/duyet/shott/compare/v0.1.22...v0.1.23) (2026-12-07)


### Features

* **analytics:** add the PostHog iOS SDK from the PostHog wizard ([33e48a1](https://github.com/duyet/shott/commit/33e48a1293c1f1bddeb007760b01284a89cb1067))
* **analytics:** send every event to GA4 through Firebase Analytics in the app ([b9eb3e4](https://github.com/duyet/shott/commit/b9eb3e47240d74c8cfa5f84464cff08a1017e80d))
* **appstore:** add the 13-inch iPad screenshot set ([49d060b](https://github.com/duyet/shott/commit/49d060bb85ccc9f52e748edc9c84adde8b349668))
* **asc:** submit the waiting version for review when the submit step is named ([637cc62](https://github.com/duyet/shott/commit/637cc62e0feba681a951456657b0dfe50f0fb8c9))
* **screens:** add a Text slide to the iPhone and iPad store sets ([8569030](https://github.com/duyet/shott/commit/856903061eee38b525c95e390f06e11089248675))
* **site:** add Google Tag Manager with consent defaults ([6de50a2](https://github.com/duyet/shott/commit/6de50a2cdd843ec0290de9bc0f53556d7a16caa2))
* **site:** link the live App Store listing with badge and QR code ([a957bf4](https://github.com/duyet/shott/commit/a957bf487f0baa7ebaca361524037147ebb32bb9))
* **site:** send website analytics to PostHog ([e00e2ef](https://github.com/duyet/shott/commit/e00e2ef0c807090b979e596dc2fe95189f79d123))
* **site:** show the launch film on the home page ([211bcde](https://github.com/duyet/shott/commit/211bcdee50df019fbfb273c2100dc699cf7301b6))
* **site:** show the Text tool on the home page ([808a57b](https://github.com/duyet/shott/commit/808a57b904f7ab0619bc54279465b0b7ef2abce3))
* **text:** add the Text tool ([890634d](https://github.com/duyet/shott/commit/890634ddfb4f6f99f7c92b3ac4eec91d239a8318))
* **text:** draw text notes in the render pipeline ([7bd2036](https://github.com/duyet/shott/commit/7bd2036b7965d3acb4143ba4fbbc7e042c5c620a))


### Bug Fixes

* **analytics:** ask again before sending to Google Analytics ([99df825](https://github.com/duyet/shott/commit/99df825d2dfb4c01b10783d2484f54187c4912f6))
* **analytics:** name Google Analytics and PostHog on the consent card and in Settings ([212299f](https://github.com/duyet/shott/commit/212299fd2c1ae829be487616e07b1705720aa471))
* **analytics:** send PostHog through its SDK only after consent, with nothing new ([8f0d832](https://github.com/duyet/shott/commit/8f0d832f70fcf1ac6edbf1bc61f6522119858340))
* **asc:** print App Store Connect's associated errors ([752deff](https://github.com/duyet/shott/commit/752defff2801ef8892ea90fe0a49cb17efe208ef))
* **privacy:** declare the system boot time API the analytics SDKs use ([2225459](https://github.com/duyet/shott/commit/2225459980cc4a2e982e760cff589cbc98048215))


### Refactoring

* **editor:** keep the pick in one Selection enum ([216de1c](https://github.com/duyet/shott/commit/216de1c894d35bc2021038642907853022b946a9))

## [0.1.22](https://github.com/duyet/shott/compare/v0.1.21...v0.1.22) (2026-12-05)


### Bug Fixes

* **privacy:** fold look-alike letters before auto-hide matches key names ([3354b72](https://github.com/duyet/shott/commit/3354b72a0c47048129ae08b79fb5e06c68b5727d))
* **privacy:** fold lower-case look-alike letters too ([debac00](https://github.com/duyet/shott/commit/debac00483f2443559c06c240dced86654b30cff))

## [0.1.21](https://github.com/duyet/shott/compare/v0.1.20...v0.1.21) (2026-12-04)


### Features

* **asc:** take China mainland off sale and attach the build to the version ([4992eff](https://github.com/duyet/shott/commit/4992effcbc3c45e111f442b75361c5843f3c84f0))
* **layout:** rotate on iPhone and run on iPad ([7e92b95](https://github.com/duyet/shott/commit/7e92b95f9532e086d29672d0e14dae7eccdd9cb8))

## [0.1.20](https://github.com/duyet/shott/compare/v0.1.19...v0.1.20) (2026-12-04)


### Features

* **editor:** order the bar Backdrop, Arrow, Hide, Crop ([e5290fa](https://github.com/duyet/shott/commit/e5290faf9a460403c5a80403ae54cdb5f68332da))
* **home:** fill the Recent grid with larger thumbnails and a time ([75c7c49](https://github.com/duyet/shott/commit/75c7c49d2f6d9f14d48e29a6784f3765cd99f50b))
* **screens:** crop one demo per feature and build GIFs from CI captures ([8403389](https://github.com/duyet/shott/commit/840338955e5f701fa556088d7701b25998e114e9))
* **site:** show a demo for every feature ([37d8ef0](https://github.com/duyet/shott/commit/37d8ef06729c4d3935222ad2ff6120e64cf8f35d))


### Bug Fixes

* **editor:** keep the backdrop while the Arrow and Hide tools are open ([f058674](https://github.com/duyet/shott/commit/f058674af85f14fe315b7fd75dacd012688898e4))
* **editor:** mark the tools an edit already uses on the bar ([c847ce2](https://github.com/duyet/shott/commit/c847ce2e624d4f2f34b73bc9c8b6d702c2cf10fd)), closes [#27](https://github.com/duyet/shott/issues/27)
* **editor:** offset an added arrow or box that would cover another exactly ([f076f3c](https://github.com/duyet/shott/commit/f076f3c2a4a460785ca65d44bfcbdac499bc48d7))

## [0.1.19](https://github.com/duyet/shott/compare/v0.1.18...v0.1.19) (2026-12-04)


### Features

* **arrows:** add the arrow model, geometry and renderer ([18fcf25](https://github.com/duyet/shott/commit/18fcf252591c0dac9a109e2d21bf8825dd4509b1))
* **arrows:** draw, bend and style arrows in the editor ([8b12833](https://github.com/duyet/shott/commit/8b12833aeb287056d1229105c20de89f0e11cbee))
* **backdrop:** inset adds space inside the card, Size stays outside ([73690b3](https://github.com/duyet/shott/commit/73690b3c2e3725c528df62bfc2d48500434c9dcb))
* **editor:** drop the Copy Text tool from the bar ([2bc47f1](https://github.com/duyet/shott/commit/2bc47f1405de680c77f59d91d04e0a3eac0b0452))


### Bug Fixes

* **arrows:** draw arrows heavier so they read on a phone ([54f2f73](https://github.com/duyet/shott/commit/54f2f735870608047245655233c214f148f3aa3f))

## [0.1.18](https://github.com/duyet/shott/compare/v0.1.17...v0.1.18) (2026-12-04)


### Bug Fixes

* **backdrop:** show progress while picked photos are saved ([6a18f35](https://github.com/duyet/shott/commit/6a18f351cba25de96ab80f2a9cc179886f20793a))
* **export:** name the real cause when an export fails ([b1add1a](https://github.com/duyet/shott/commit/b1add1a0dbb07b576dbf33f6e87514a5f5199270))
* **export:** show the real cause when Copy or Save fails ([b83561d](https://github.com/duyet/shott/commit/b83561d5fb4d1b3c797f518a4a7aaa96f160f668))
* **home:** open a recent edit once, and show that it is loading ([bdcc96c](https://github.com/duyet/shott/commit/bdcc96ce9e7563666663bf4c07aad023ada39ee7))
* **site:** match the browser theme color to the page ([edd2ad5](https://github.com/duyet/shott/commit/edd2ad54ee56eb78042b40afd5c8609bce660e01))

## [0.1.17](https://github.com/duyet/shott/compare/v0.1.16...v0.1.17) (2026-12-04)


### Features

* **site:** show hiding and copying text on the home page ([12829c2](https://github.com/duyet/shott/commit/12829c268da8d31b6ae6d62c51a0b767b46ec6ca))


### Bug Fixes

* **home:** check the clipboard after Copy records its own change count ([adcd703](https://github.com/duyet/shott/commit/adcd703d68ad647456991a218730d580005448f0))
* **home:** don't offer to paste the image Shott just copied ([a8d5605](https://github.com/duyet/shott/commit/a8d5605eb294814b5a3abbec3b6ffd0e458f8e6e))
* **redact:** keep the Hide panel whole when the strength slider shows ([e40b570](https://github.com/duyet/shott/commit/e40b570d7a5ea531ab63dc845e0c7b9188b49ca9))


### Performance

* **render:** blur a photo backdrop once and reuse it across slider steps ([05ff44b](https://github.com/duyet/shott/commit/05ff44b8c5a7be899b743d67b7eac827c98e08da))
* **share:** close the share sheet at once and send its events from the app ([076a37c](https://github.com/duyet/shott/commit/076a37c7ad4f3c8c380984a56543243b57d4e33d))

## [0.1.16](https://github.com/duyet/shott/compare/v0.1.15...v0.1.16) (2026-12-04)


### Features

* **backdrop:** remember Remove, so new screenshots open with no backdrop ([ce8d907](https://github.com/duyet/shott/commit/ce8d9078f82663ffd24ba1e5f2b19f1258109e00))
* **store:** show auto-hide, wallpapers and the dark editor in the slides ([b766f7b](https://github.com/duyet/shott/commit/b766f7b4c58728c9628ff797a990529390608bfd))


### Bug Fixes

* **editor:** replace a toast whole, so its message never slides in apart from its card ([c1b2bac](https://github.com/duyet/shott/commit/c1b2bac2629098d03c89e14cfcc5d05709301697))

## [0.1.15](https://github.com/duyet/shott/compare/v0.1.14...v0.1.15) (2026-12-04)


### Features

* **backdrop:** hold a picked photo to delete it ([169dd3d](https://github.com/duyet/shott/commit/169dd3d80eabbed478d701a526bb611e05281718))
* **backdrop:** pick several photos at once and keep 12 ([d92c7df](https://github.com/duyet/shott/commit/d92c7dfbc18ecaaf9e43e83c8a888e5f9c391d6e))
* **launch:** color the launch screen like the page (U13) ([fb8d72b](https://github.com/duyet/shott/commit/fb8d72b3ee1aec332104732778e0d86a9f413486))


### Bug Fixes

* **a11y:** stack Hide buttons at large text, space the crop chip, shorten the hint ([aeacf5d](https://github.com/duyet/shott/commit/aeacf5d989c959af7a07e260968ef0e08a0fd377))
* **editor:** a pinch no longer arms the hold that copies words ([7991248](https://github.com/duyet/shott/commit/799124898f2e4128614c7f36821bbafc250d4960))
* **editor:** clip the zoomed picture to the canvas ([ac86de9](https://github.com/duyet/shott/commit/ac86de9c9aaf48d028e09460aef0435993edbdd5))
* **home:** keep the Paste button dark in dark mode (U11) ([9112617](https://github.com/duyet/shott/commit/9112617d01a27382202115b366ccb69fb0364283))
* **recents:** scale what a text box remembers as drawn with the picture ([d200f4a](https://github.com/duyet/shott/commit/d200f4a2367512b564485f03e0ab876af80730b3))
* **screens:** use a pastel the theme has, and lint the slide pastels ([4466802](https://github.com/duyet/shott/commit/44668024a23c85dee7044066d26e6fd8103e2d62))
* **settings:** say Recent edits cleared only when the photos are gone (X25) ([5c572eb](https://github.com/duyet/shott/commit/5c572eb193d91bf2712394854295ec66bf3dea4d))

## [0.1.14](https://github.com/duyet/shott/compare/v0.1.13...v0.1.14) (2026-12-03)


### Features

* **backdrop:** add removeAll to delete every picked photo ([18afd17](https://github.com/duyet/shott/commit/18afd176b92b1799d00d319b1e63f8d422d5b59a))


### Bug Fixes

* **a11y:** give the tool buttons VoiceOver actions, fit panel labels, fail new audit types ([ecfaa47](https://github.com/duyet/shott/commit/ecfaa47e56036899830e1bd08e1fe67080019fae))
* **analytics:** read the opt-out again when it matters and keep a failed batch ([73cf456](https://github.com/duyet/shott/commit/73cf456fb09477c537c025b9b691e82e33c748f6))
* **autohide:** catch accented emails, quoted key names and an address ending a sentence ([1a6f7e4](https://github.com/duyet/shott/commit/1a6f7e4156ddaf91025dae60547eadfe26034dad))
* **ci:** make tester text inert, fail a broken feedback pull, never cancel the screens push ([1477217](https://github.com/duyet/shott/commit/14772179b7b9b9736108bd4725ef9bfc8f930dfa))
* **editor:** a tap never edits a box, the bar leaves the zoomed view and can be moved ([085b4d0](https://github.com/duyet/shott/commit/085b4d0b530f26006244632688bcfc6c2f1b425f))
* **editor:** Area hides the box the user drew, not the shrunken outline ([f14f833](https://github.com/duyet/shott/commit/f14f833131dd4f392a8f59e006f129044e1bc205))
* **editor:** Copy and Save still keep an untouched screenshot; only leaving waits for a box first ([1238f83](https://github.com/duyet/shott/commit/1238f832378ef0b5cf52cafc94f2756531a61f9b))
* **editor:** draw boxes while zoomed in ([4eb16e5](https://github.com/duyet/shott/commit/4eb16e57513f5d7c24bf6e506b7d47fe8e51cfd1))
* **editor:** keep a box still being placed, longer notices, shared burn for the Text tool, bar at large text ([a384442](https://github.com/duyet/shott/commit/a38444257263957c1e70aec33a9686de04624eb2))
* **home:** give the share sheet the page background ([03e1304](https://github.com/duyet/shott/commit/03e130454b4ca9d074c1bc1ac1d9746a2b78e77b))
* **privacy:** declare the file timestamp read in both manifests ([be6d284](https://github.com/duyet/shott/commit/be6d284f1e22822e538ba33dc38cb54fe646ab68))
* **render:** hold renders in the share extension to 12 megapixels ([ddf8479](https://github.com/duyet/shott/commit/ddf84793303c5d69881f781109dfdb2d14b94ad6))
* **settings:** Clear also removes the photos picked as backdrops ([673c4ea](https://github.com/duyet/shott/commit/673c4ea6291f6f70677492dec64af50fbcbb6a96))


### Performance

* **backdrop:** blur a wallpaper at most 1024 pixels wide, not canvas size ([3cfa0fe](https://github.com/duyet/shott/commit/3cfa0feca7912f29278b7b76fbe1f8a780fcc79d))


### Refactoring

* **action:** use EditorView directly and size the capsules to the touch target ([19a490a](https://github.com/duyet/shott/commit/19a490aa95191620e515a0645820bc780a11b53c))
* **design:** add CropHandle.corners, point(in:) and Theme.softFill ([8a28757](https://github.com/duyet/shott/commit/8a28757cff8478c531c4a759b76827603ba36ac7))
* **design:** drop unused cases, wrappers and restating comments ([6290ce4](https://github.com/duyet/shott/commit/6290ce488afc54998f0ec99377ae2f09ee82c3a1))
* **editor:** read setting names from SettingKey, one active redact choice, drop dead code and restating comments ([d1b3651](https://github.com/duyet/shott/commit/d1b3651821792bf4654c4563424d82337551ebd8))
* **home:** drop comments that restate the code ([7a2748b](https://github.com/duyet/shott/commit/7a2748bbca78a528cbf30d926c1471d5b7a7d24b))
* **kit:** encode JPEG in Exporter, share the header size read, drop the unused loader cap ([8bfbbe8](https://github.com/duyet/shott/commit/8bfbbe8bafe0ddc02a1589fab179d5d6efdf8150))
* **recents:** drop a comment that restates the function ([7975525](https://github.com/duyet/shott/commit/7975525d9816d60368c692e89a0519405d1df28a))
* **settings:** read the setting names from SettingKey ([2f479d7](https://github.com/duyet/shott/commit/2f479d7a58eb36033ab638423a8a708007a14342))
* **shared:** add SettingKey for the stored setting names ([409d50d](https://github.com/duyet/shott/commit/409d50d418cd6ab344d29174d04154128962f6f6))

## [0.1.13](https://github.com/duyet/shott/compare/v0.1.12...v0.1.13) (2026-12-03)


### Features

* **analytics:** count the steps in each editing loop ([f78ad93](https://github.com/duyet/shott/commit/f78ad939d4aa8459307e5e823c9ffa4dfb0b1fcb))
* **analytics:** send an event when an image or a Recent edit fails to open ([d8365a2](https://github.com/duyet/shott/commit/d8365a2dcf1a8d958b5df5321d6c7466330ef3e6))
* **backdrop:** add color-field, holographic and pixel-art wallpapers ([2dba2ad](https://github.com/duyet/shott/commit/2dba2ad1cc5ebdb6fd4d621cb95183a786371819))
* **backdrop:** remember the last backdrop for new screenshots ([ac4bbe3](https://github.com/duyet/shott/commit/ac4bbe360329a04b61c2fb031073b08012ffa29b))
* **backdrop:** replace the wallpapers with soft film-grain art ([728d515](https://github.com/duyet/shott/commit/728d5156e9e21884983d2148b9fc3b6a7b92991b))
* **home:** make the top card Paste or Edit latest, and drop the floating button ([265776b](https://github.com/duyet/shott/commit/265776b208e6df18a32f8d33bce59ba182b74b22))
* **home:** remove Edit latest ([d8ecf87](https://github.com/duyet/shott/commit/d8ecf872e0a2e6e56f4e4aade84ab80a37230d43))
* **redact:** auto-hide short passwords, bearer tokens, UUID and hex keys, OTP seeds and named phone and card numbers ([62dc8fe](https://github.com/duyet/shott/commit/62dc8fe9fb9deb92bb98e0b864053888974c60f5))
* **redact:** show the box's styles inline, with no options toggle ([cd8c558](https://github.com/duyet/shott/commit/cd8c55812da7db56a40be6130533cacc9c149cd1))
* **settings:** clear recent edits, and keep them out of backups ([767b2d7](https://github.com/duyet/shott/commit/767b2d775f8087bfec8ac3a379f1ea96994deaa9))


### Bug Fixes

* **a11y:** fuller labels for Recent tiles and the export menu ([340824e](https://github.com/duyet/shott/commit/340824edbeb1d90f073ff02b7ab7b97be3e8703e))
* **a11y:** hold the tool demo still with Reduce Motion ([8b607e9](https://github.com/duyet/shott/commit/8b607e9f5ef05fbf297b520befa4753bfa141b98))
* **a11y:** respect Reduce Motion, fix secondary text contrast and the consent card wording ([d4c86a1](https://github.com/duyet/shott/commit/d4c86a167ece654082215ee79ac0ab02e494174d))
* **a11y:** VoiceOver actions for boxes, crop, backdrop and zoom; 44pt targets; panels scroll at large text; slimmer Hide panel with Copy ([d3e01ab](https://github.com/duyet/shott/commit/d3e01ab77ef144ffc6a5d28b5557ffb4590d7189))
* **backdrop:** build the swatch row before the scroll reader ([b8dd678](https://github.com/duyet/shott/commit/b8dd6784a34f5a0a97f5a94710250643d1818d0c))
* **backdrop:** keep the default backdrop's photo when a Recent is reopened ([2691251](https://github.com/duyet/shott/commit/26912515247cac039ef14dce33bfd9539995756c))
* **backdrop:** lock the photo folder across the app and the share extension ([c5ad1b0](https://github.com/duyet/shott/commit/c5ad1b0f25454941d70c717ea4a3a5fbca4ad759))
* **crop:** free the crop when Undo takes its aspect away ([1322654](https://github.com/duyet/shott/commit/1322654066218eb28a1114c498c3783ec04e0732))
* **design:** use Theme.accent for the backdrop rings; wait for the extension to close in its UI test ([d369d7a](https://github.com/duyet/shott/commit/d369d7a582d96f8c7b1a17abe953331c0bfcbbfa))
* **editor:** close once when Back is tapped right after Copy ([833786f](https://github.com/duyet/shott/commit/833786f6f6a41c9feb078bf408cc95b870465655))
* **editor:** give the image more room above the Hide panel ([6216a79](https://github.com/duyet/shott/commit/6216a79eaa3de98626b08ed8ce62837f02145059))
* **editor:** keep the first-run hint off the tools ([f91edad](https://github.com/duyet/shott/commit/f91edade4b1642b83e8deab7a2eb06c4680aa1f4))
* **editor:** let a resize end through finishReshape, not a hold ([959322a](https://github.com/duyet/shott/commit/959322a532cbcc410805da5e7100dfa28b725a63))
* **editor:** read the turned picture through the render cache and handle a failed turn ([5871a23](https://github.com/duyet/shott/commit/5871a23ca860f6f5c400a990da58f548e36a7098))
* **editor:** split the VoiceOver box element so it type-checks ([d21bcc4](https://github.com/duyet/shott/commit/d21bcc42ddd556102a20e539234cf6b0fcacd915))
* **editor:** wait for a box that is still being placed before Copy, Save, Share or Recent ([6e64ea0](https://github.com/duyet/shott/commit/6e64ea017800f6306a3dd007032c8717f3c01ae0))
* **export:** throw when a bitmap or the PNG encoder fails instead of crashing ([6af757e](https://github.com/duyet/shott/commit/6af757e32dbd5bcbe985019cea3f4b3ad6dfada4))
* **extension:** cap a shared image by pixel count, not by its long side ([edbbbc6](https://github.com/duyet/shott/commit/edbbbc6d50600f76b9d1972219874bba7826b24d))
* **extension:** leave out buttons that cannot work in the share sheet ([0589e94](https://github.com/duyet/shott/commit/0589e946a07d15c2c616199edebf37d6cad88818))
* **extension:** show a spinner with Cancel while the shared image loads, and end the request once ([83cfb7a](https://github.com/duyet/shott/commit/83cfb7a832b13aaa67cab7eee8917d4ca9188025))
* **home:** share from a folder of its own and remove it when the sheet closes ([0d8a0b2](https://github.com/duyet/shott/commit/0d8a0b264333428d83466c764110e2f9dc950224))
* **import:** hold a UIImage to the pixel caps, try every way an image is offered, and decode the shortcut image off the main thread ([e9515eb](https://github.com/duyet/shott/commit/e9515ebdba05b816947091ca70c3fa788199e078))
* **import:** keep the provider loaders on the main actor ([7aca342](https://github.com/duyet/shott/commit/7aca342590202604a30d15d1650557343fbbccdd))
* **recent:** do not lose an edit that is still being saved ([8fd1494](https://github.com/duyet/shott/commit/8fd14944e180336d41943d0be17010a9b174031d))
* **recent:** keep an edit this version cannot read instead of deleting it, and reuse the burned-in shot for its thumbnail ([e76c8d0](https://github.com/duyet/shott/commit/e76c8d0d44d9cff9695b3288d4add947d3b6bbf9))
* **recent:** keep boxes on the right pixels when a Recent is decoded smaller, and open Recents at the extension budget ([01abe6e](https://github.com/duyet/shott/commit/01abe6e98392c39ee3962eeb74db2d0325226f7a))
* **recent:** keep one Recent when two saves of a new edit overlap ([7523516](https://github.com/duyet/shott/commit/7523516490c6b5ac7325ff79b83da4b257cbc06a))
* **recent:** stop Recent at a total size, dropping the oldest edits first ([0025422](https://github.com/duyet/shott/commit/002542208c03304d3c5d5b5c6b039c54666461bf))
* **redact:** auto-hide secrets whose name is joined with an underscore ([796af18](https://github.com/duyet/shott/commit/796af1876fd162cf6b0a64dc1a16c3faa24fcb91))
* **redact:** detect the language of text so a text box covers non-English lines ([9a06d7a](https://github.com/duyet/shott/commit/9a06d7a5ec309b664623c2aac94c50aa67e84bcf))
* **redact:** hide a private detail that only sits inside a text box's outline ([332d692](https://github.com/duyet/shott/commit/332d69209e7527a0045bb7b6243140d8a4f269df))
* **redact:** keep the box's bar while its strength slider is dragged ([9082e3f](https://github.com/duyet/shott/commit/9082e3f176c60660161772e66894ec3ecdfc11f8))
* **redact:** keep the soft end of the blur strong enough to hide ([b05d4d0](https://github.com/duyet/shott/commit/b05d4d0fc403a7c48a0fa025cac79a96a5633a4b))
* **redact:** keep what auto-hide found when the picture is turned meanwhile ([fe6d8d1](https://github.com/duyet/shott/commit/fe6d8d17fb6d60ef176c58922872cb8b2bc9ccf7))
* **redact:** make pixelate blocks too big to read a line through ([bf44322](https://github.com/duyet/shott/commit/bf44322ab70935fcfa45e9e86e1e951134e5cc1f))
* **redact:** never shorten a failing card number into one that passes Luhn ([f5d0efa](https://github.com/duyet/shott/commit/f5d0efa7d7d843bff8078a70ad49248eb24186dc))
* **redact:** say so when a text box found far less than the box that was drawn ([fd6352c](https://github.com/duyet/shott/commit/fd6352ca257e205561adea562c583c7e934e31cb))
* **redact:** skip a private detail only when a burned-in word covers all of it ([793bf61](https://github.com/duyet/shott/commit/793bf6160a1fef73a015061fd6b09761453e0d51))
* **render:** throw when a turn or crop cannot be made, and pad words before the crop ([4b868eb](https://github.com/duyet/shott/commit/4b868ebd0c3d295ead227c98a27b1bbbd1170c39))
* **settings:** show a switch that is on in dark mode ([972edb5](https://github.com/duyet/shott/commit/972edb5992da0a51fbe1a3bf82469f65643c2df1))
* **text:** clear the Copied bar after a hold-copy with no tool open ([0170577](https://github.com/duyet/shott/commit/0170577d7a0fc463dc6967bbc3b411f72d7028fe))
* **text:** copy only the text a box does not hide ([b2a38fa](https://github.com/duyet/shott/commit/b2a38fa88b8e8cc405a5ead1ac8a679a00399581))


### Performance

* **redact:** burn in only the part of the image the boxes reach ([de89dfa](https://github.com/duyet/shott/commit/de89dfa46cf97a7e56bd1bb8cf0d77d52157f05c))
* **render:** keep a long capture in the render cache and turn the source once ([cf2c394](https://github.com/duyet/shott/commit/cf2c394dd9e63e027fa74bac747fd18876efa132))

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
