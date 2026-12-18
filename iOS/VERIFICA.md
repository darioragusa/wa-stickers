# Verifica dei requisiti della libreria sticker

- La libreria parte vuota: gli sticker, i tray e gli audio di esempio sono stati rimossi dal target e dal progetto. `sticker_packs.wasticker` rimane per consultazione, ma il flusso della lista non lo legge.
- Pacchetti e sticker sono conservati in due tabelle SQLite, con immagini e audio in BLOB. Sono disponibili creazione/eliminazione dei pacchetti e aggiunta/eliminazione degli sticker.
- Il database può essere esportato e importato; il ripristino sostituisce la libreria dopo i controlli di integrità. È possibile salvare manualmente il backup in iCloud Drive tramite File. La sincronizzazione automatica multi-dispositivo non è implementata: non viene sincronizzato un database SQLite aperto.
- Le immagini statiche vengono adattate a 512×512 e convertite in PNG; se necessario viene ridotto progressivamente il dettaglio per rispettare il limite. Si può aggiungere una breve didascalia agli sticker statici.
- Gli sticker animati possono essere importati da WebP, GIF o dai primi 10 secondi di un MP4, con adattamento a 512×512 e tentativi di compressione. Se non è possibile rispettare i limiti, l'importazione fallisce con un messaggio.
- È possibile associare audio Opus/M4A già conforme. La conversione dell’audio MP4 usa libopus inclusa nel pacchetto FFmpegKit e va verificata su dispositivo.
- L'invio a WhatsApp mantiene serializzazione e protocollo originali e usa i pacchetti letti dal database. Non viene prodotto un file `.wasticker` esportabile separato: lo scambio originale avviene tramite pasteboard.
- È stata verificata la compilazione per iPhone; la prova di funzionamento su simulatore ARM precedente usava una copia temporanea con un diverso codec WebP. Il framework WebP originale del progetto non supporta il simulatore ARM.
