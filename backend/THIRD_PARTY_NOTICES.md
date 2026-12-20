# Backend third-party notices

## jpeg-js 0.4.4

The pinned package is used for bounded JPEG validation. Synthetic tests also use its encoder. It has no runtime package dependencies.

- Package copyright: Copyright (c) 2014, Eugene Ware. Package metadata identifies **BSD-3-Clause**, not MIT. The exact installed notice is [licenses/jpeg-js-BSD-3-Clause.txt](licenses/jpeg-js-BSD-3-Clause.txt).
- Decoder copyright: Copyright 2011 notmasteryet. Licensed under the Apache License, Version 2.0. The complete license is [licenses/Apache-2.0.txt](licenses/Apache-2.0.txt). This attribution is present in the installed decoder source and package README.
- Encoder copyright: Copyright (c) 2008, Adobe Systems Incorporated. The exact installed encoder notice is [licenses/jpeg-js-Adobe-encoder.txt](licenses/jpeg-js-Adobe-encoder.txt). JavaScript port by Andreas Ritter, 11/2009.

Source and license provenance: [jpeg-js repository](https://github.com/jpeg-js/jpeg-js), installed npm package `jpeg-js@0.4.4` (`LICENSE`, `lib/decoder.js`, `lib/encoder.js` and `README.md`), and [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0.txt).

## Name filter word lists

Some entries in the display name filter list, kept privately and loaded by the Worker from secrets (`src/name-filter.ts`), were taken and adapted from three MIT-licensed word lists: [profanity-list](https://github.com/dsojevic/profanity-list) (Copyright (c) 2021 David Sojevic), [cuss](https://github.com/words/cuss) (Copyright (c) 2016 Titus Wormer) and [obscenity](https://github.com/jo3-l/obscenity) (Copyright © 2025 Joseph Liu). The exact notices are in [game/assets/licenses/name-filter-word-lists-MIT.txt](../game/assets/licenses/name-filter-word-lists-MIT.txt).

These backend dependency notices are separate from the native Android app's in-app license catalog.
