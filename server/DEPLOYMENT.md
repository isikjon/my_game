# Отдельный запуск «Своей Игры»

Этот unit запускает API «Своей Игры» отдельным системным пользователем, только
на localhost, и использует отдельную базу SQLite. Он не останавливает и не
меняет другие службы на VDS.

## Подготовка VDS

Создайте отдельную учётную запись и каталоги:

```sh
sudo useradd --system --user-group --home /opt/svoya-igra --shell /usr/sbin/nologin svoya-igra
sudo install -d -o root -g svoya-igra -m 0750 /opt/svoya-igra
sudo install -d -o svoya-igra -g svoya-igra -m 0750 /var/lib/svoya-igra
```

Разверните исходники только в `/opt/svoya-igra`, установите зависимости из
`server/package-lock.json`, затем назначьте каталогу приложения владельца
`root:svoya-igra` и права чтения для группы `svoya-igra`. Файлы базы данных
должны храниться только в `/var/lib/svoya-igra`.

Установите unit:

```sh
sudo install -m 0644 server/deploy/svoya-igra.service /etc/systemd/system/svoya-igra.service
sudo systemctl daemon-reload
sudo systemctl enable --now svoya-igra.service
```

Проверяйте и перезапускайте только эту службу:

```sh
sudo systemctl status svoya-igra.service
sudo systemctl restart svoya-igra.service
curl http://127.0.0.1:3000/health
```

Скопируйте `server/deploy/nginx.conf.example` в отдельный файл сайта Nginx и
замените `your-domain.example` и пути сертификата на значения этого проекта.
Конфигурация раздаёт Flutter Web с `/var/www/svoya-igra/web`, а `/api/`,
`/health` и `/socket.io/` направляет к отдельному API. Так web, Android и iOS
используют один HTTPS endpoint и один сервер с WebSocket. Порт `3000` не следует
открывать в Интернет напрямую.

Установите `server/deploy/svoya-igra-logrotate` в `/etc/logrotate.d/svoya-igra`.
Nginx пишет отдельные технические журналы для этого проекта; ротация хранит их
до 14 дней. Игровые партии и список команд удаляются из приложения ведущим.

Соберите web-клиент для корня домена. `API_BASE_URL` должен быть тем же доменом,
с которого открывается сайт: иначе браузер будет отправлять запросы на другой
адрес и может их блокировать. Сборка идёт в wasm-варианте (`--wasm`): первая
загрузка около 2,6 МБ вместо около 3,8 МБ, а браузеры без поддержки wasm получают
JS-версию сами. `--pwa-strategy=none` отключает Service Worker: без него Flutter
заранее скачивал бы около 33 МБ при первом визите. `--no-web-resources-cdn`
кладёт движок рядом с сайтом, без загрузки с Google CDN.

```sh
flutter build web --release --wasm --base-href=/ --no-web-resources-cdn --pwa-strategy=none --dart-define=API_BASE_URL=https://your-verified-domain.example
cp server/deploy/flutter_service_worker_killswitch.js build/web/flutter_service_worker.js
```

Разместите содержимое `build/web/` в `/var/www/svoya-igra/web/`. Не заменяйте
каталог целиком: внутри `web/delivery/` лежит другой проект. Заливайте без
удаления и без служебных файлов:

```sh
rsync -rltpD --no-owner --no-group --exclude='/delivery/' --exclude='._*' --exclude='*.symbols' build/web/ root@SERVER:/var/www/svoya-igra/web/
```

Сжатие Brotli на 20–25% меньше gzip. Файлы `.br` нужно создавать после каждой
сборки и заливать вместе с остальными файлами. Старые `.br` оставлять нельзя:
браузер получит прежний код. На сервере нужны пакеты
`libnginx-mod-http-brotli-filter` и `libnginx-mod-http-brotli-static`, на Mac —
`brew install brotli`. В nginx для этих файлов стоят `brotli_static on;` рядом
с `gzip_types` (см. `server/deploy/nginx.conf.example`).

```sh
cd build/web && for f in index.html flutter_bootstrap.js flutter.js flutter_service_worker.js main.dart.mjs main.dart.js main.dart.wasm canvaskit/canvaskit.js canvaskit/canvaskit.wasm canvaskit/chromium/canvaskit.js canvaskit/chromium/canvaskit.wasm canvaskit/skwasm.js canvaskit/skwasm.wasm manifest.json version.json assets/AssetManifest.bin.json assets/FontManifest.json assets/assets/fonts/Roboto-Regular.ttf assets/assets/fonts/Roboto-Medium.ttf assets/assets/fonts/Roboto-Bold.ttf; do brotli -q 11 -f -k "$f"; done
cd ../..
```

Шрифт Roboto лежит в самой сборке (`assets/assets/fonts/`), поэтому Google Fonts
не нужен. Файлы вырезаны из Roboto (Apache 2.0): см. `assets_source/fonts/README.md`.

Для временной проверки веб-версии по IPv4 можно собрать её отдельно:

```sh
flutter build web --release --base-href=/ --dart-define=API_BASE_URL=http://159.194.220.7
```

В этом случае установите `server/deploy/nginx-ip-temporary.conf.example` как
отдельный сайт Nginx на порту 80. Такая сборка предназначена только для
браузерного предпросмотра. Android и iOS продолжают требовать HTTPS.

## HTTPS на IPv4 без домена

Let's Encrypt выдаёт доверенные сертификаты для IP-адресов с профилем
`shortlived`, сроком примерно шесть дней. Certbot 5.4+ поддерживает получение
такого сертификата через `webroot`:
https://letsencrypt.org/2026/03/11/shorter-certs-certbot.html

После проверки принадлежности IP серверу установите Certbot в отдельный venv
`/opt/svoya-certbot`, создайте `/var/lib/letsencrypt` с правами чтения Nginx и
включите HTTP-конфигурацию с location `/.well-known/acme-challenge/`.
Запросите сертификат для `159.194.220.7` с параметрами `certonly --webroot
--webroot-path /var/lib/letsencrypt --ip-address 159.194.220.7
--preferred-profile shortlived --cert-name svoya-igra-ip`.

Установите `nginx-ip-https.conf.example`, выполните `nginx -t` и перезагрузите
конфигурацию Nginx. После получения доверенного сертификата web, Android и iOS
собираются с `--dart-define=API_BASE_URL=https://159.194.220.7`.

Установите `svoya-igra-cert-renew.service` и `svoya-igra-cert-renew.timer`,
включите timer и проверьте `certbot renew --cert-name svoya-igra-ip --dry-run`.
Короткий срок сертификата требует работающего автоматического продления;
продление и перезагрузка Nginx выполняются на сервере независимо от Mac.

Созданные игры и общий список команд хранятся до удаления пользователем.
Завершение партии сохраняет её настройки для повторного запуска; при новом
старте счёт и отметки использованных вопросов сбрасываются.

## Android release

Создайте upload keystore в аккаунте владельца приложения. Храните keystore и
пароли у владельца; не добавляйте их в Git. Скопируйте
`android/key.properties.example` в `android/key.properties`, заполните его и
положите keystore по указанному пути. Этот файл исключён из Git.

Соберите Android App Bundle:

```sh
flutter build appbundle --release --dart-define=API_BASE_URL=https://your-verified-domain.example
```

Этот проект собирается с `targetSdk 36`, который требуется Google Play для
новых приложений и обновлений с 31 августа 2026 года. Загрузка в Play Console
должна выполняться из аккаунта выбранного издателя. Если это личный аккаунт,
созданный после 13 ноября 2023 года, Google требует закрытый тест минимум с 12
участниками, которые непрерывно подключены 14 дней, прежде чем открыть
производственный релиз.

Для публикации в Google Play загрузите сборку из Play Console нужного издателя.
Имя издателя берётся из аккаунта магазина, а не из строки приложения. Android
package ID новой карточки должен совпадать с `applicationId` в сборке. Текущий
iOS Bundle ID оставлен без изменения до подтверждения App Store карточки и
команды подписи.
