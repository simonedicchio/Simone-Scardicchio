# Font comics

Il codice cerca **ComicNeue-Regular** e **ComicNeue-Bold**. Comic Neue è distribuito con licenza SIL Open Font License 1.1: può essere usato e incorporato in app, mantenendo la licenza OFL con il font.

In questo ambiente Linux il file binario del font non è stato scaricato/incorporato. Prima della build:

1. Scarica Comic Neue dalla pagina ufficiale Google Fonts o dal repository del progetto Comic Neue.
2. Copia in questa cartella esattamente:
   - `ComicNeue-Regular.ttf`
   - `ComicNeue-Bold.ttf`
   - `OFL.txt` (licenza inclusa nel pacchetto)
3. Rigenera il progetto XcodeGen: la cartella `Fonts` è già inclusa nel target keyboard (esclude .md/.txt dalle risorse, quindi conserva `OFL.txt` nel sorgente ma non lo copia nell'app; per distribuzione pubblica includilo anche nelle risorse/crediti).

Se i TTF mancano, la tastiera usa automaticamente Chalkboard SE se disponibile, altrimenti font di sistema pesante: funziona, ma l'effetto comics è ridotto.
