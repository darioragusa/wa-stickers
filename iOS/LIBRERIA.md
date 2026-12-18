# Libreria sticker iOS

L'app parte con una libreria vuota. Il pulsante `+` permette di creare pacchetti statici o animati, esportare un'istantanea SQLite e ripristinarla. Il ripristino sostituisce la libreria corrente. Tramite il pannello di condivisione si può salvare il backup anche in File/iCloud Drive; non è una sincronizzazione automatica tra dispositivi. Il database attivo rimane in Application Support, per evitare la sincronizzazione diretta di un database SQLite aperto.

All'interno di un pacchetto il pulsante `+` importa immagini statiche oppure WebP animati, GIF e MP4. Le immagini statiche vengono adattate a 512×512 e convertite in PNG; se necessario viene progressivamente ridotto il dettaglio per rispettare il limite. È possibile aggiungere una breve didascalia. I video sono limitati ai primi 10 secondi e vengono convertiti in WebP animati; i WebP già conformi vengono mantenuti, altrimenti si tenta di ricodificarli. Se non è possibile rispettare i limiti, l'importazione segnala un errore.

È possibile includere l’audio di un MP4, codificato in Ogg Opus, oppure associare separatamente un file Ogg Opus o M4A conforme.

Gli sticker e l'audio di esempio non sono più inclusi. `sticker_packs.wasticker` rimane soltanto come riferimento e non viene caricato dall'app. Per inviare un pacchetto WhatsApp l'app costruisce i dati a partire dalla libreria e usa il protocollo pasteboard dell'esempio originale; non viene creato un file `.wasticker` esportabile. È necessario configurare un bundle identifier diverso da quello di esempio e avere WhatsApp installato.

Il codec WebP è fornito da `WebP.xcframework`, con `SharpYuv.xcframework`, `WebPMux.xcframework` e `WebPDemux.xcframework` collegati per conversione, mux e animazioni. La sostituzione del vecchio `WebP.framework` è stata verificata con build riuscite per iPhone arm64, simulatore arm64 e simulatore x86_64.
