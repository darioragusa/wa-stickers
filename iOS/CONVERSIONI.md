# Conversioni video e audio

FFmpegKit è stato rimosso. I codec sono forniti localmente da `iOS/Frameworks`: `libopus.xcframework` contiene le slice per iPhone e simulatore, con licenza BSD upstream in `OPUS-COPYING.txt`; `WebP.xcframework` è affiancato da `SharpYuv.xcframework`, `WebPMux.xcframework` e `WebPDemux.xcframework`.

Per MP4, AVFoundation estrae al massimo 9,9 secondi di audio in PCM mono/48 kHz e i fotogrammi video. `StickerOpusEncoder.m` codifica il PCM in Ogg Opus usando il framework locale; WebP.xcframework genera l’animazione WebP; SharpYUV fornisce la conversione colore e i componenti mux/demux supportano la codifica e la lettura delle animazioni. GIF e WebP animati sono letti da YYImage e ricodificati/validati con lo stesso codec. PNG statici, ridimensionamento e didascalia meme sono gestiti con UIKit.

Build verificate con successo per iPhone arm64, simulatore arm64 e simulatore x86_64 usando i nuovi XCFramework. Il vecchio `WebP.framework` è stato rimosso. L’esportazione verso WhatsApp non è stata modificata.
