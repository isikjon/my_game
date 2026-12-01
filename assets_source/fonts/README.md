# Roboto для приложения

В `assets/fonts/` лежат вырезанные из Roboto начертания 400, 500 и 700: только
латиница, кириллица и знаки препинания. В `pubspec.yaml` они подключены как семейство
`Roboto`, поэтому веб-версия не загружает шрифт с fonts.gstatic.com.

- Источник: `Roboto-Regular.ttf`, `Roboto-Medium.ttf`, `Roboto-Bold.ttf` из Flutter SDK
  (`flutter/bin/cache/artifacts/material_fonts/`).
- Лицензия: Apache License 2.0, текст в `Roboto_LICENSE.txt` (этой папки).
- Подмножество (нужен пакет `fonttools`, `pip install fonttools`):

```sh
pyftsubset Roboto-Regular.ttf --unicodes="U+0000-00FF,U+0131,U+0152-0153,U+02BB-02BC,U+02C6,U+02DA,U+02DC,U+0400-045F,U+0490-0491,U+04B0-04B1,U+2000-206F,U+2074,U+20AC,U+2116,U+2122,U+2191,U+2193,U+2212,U+2215,U+FEFF,U+FFFD" --no-hinting --output-file=Roboto-Regular.ttf
```

Символ ʻ (U+02BB) в исходном Roboto отсутствует, поэтому в интерфейсе он выводится
запасным шрифтом.
