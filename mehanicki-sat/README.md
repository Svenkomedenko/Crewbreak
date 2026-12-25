# Mehanički ručni sat – rastavljeni 3D prikaz

* `index.html` – interaktivna stranica (Three.js 0.180.0 s CDN-a, bez build alata). Otvorite je u pregledniku uz internetsku vezu.
* `video/sat.mp4` – film iz iste scene: sastavljanje, rastavljanje i ponovno sastavljanje.
* `video/film.js`, `render.js`, `zvuk.py` – scenarij, iscrtavanje kadrova i sinteza zvuka.

U rastavljenom prikazu navedeni su samo glavni sklopovi (popis `GLAVNI`; na mobitelu njih deset). Naziv i opis svakog dijela otvaraju se dodirom ili klikom na taj dio. Na uspravnom zaslonu dijelovi se nižu odozgo prema dolje.

Tablica `DIJELOVI` na početku skripte jedino je mjesto na kojemu se određuju položaj, smjer i redoslijed rastavljanja.

Ponovna izrada filma (potrebni su Node.js, Playwright, Python s paketom NumPy i ffmpeg):

```bash
node video/render.js kadrovi
python3 video/zvuk.py zvuk.wav
ffmpeg -framerate 30 -i kadrovi/%05d.jpg -i zvuk.wav -c:v libx264 -crf 17 -preset slow -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -movflags +faststart video/sat.mp4
```
