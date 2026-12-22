#!/bin/sh
# Ekran görüntüsü yazı tipleri (Google Fonts, OFL): sh tool/store/fonts.sh <klasör>
mkdir -p "$1"; B=https://raw.githubusercontent.com/google/fonts/main/ofl
for f in bebasneue/BebasNeue-Regular dmserifdisplay/DMSerifDisplay-Regular dmserifdisplay/DMSerifDisplay-Italic anton/Anton-Regular righteous/Righteous-Regular playfairdisplaysc/PlayfairDisplaySC-Bold abrilfatface/AbrilFatface-Regular; do
  curl -sfL -o "$1/$(basename $f).ttf" "$B/$f.ttf" || { echo "inmedi: $f"; exit 1; }
done
curl -sfL -o "$1/Inter.ttf" "$B/inter/Inter%5Bopsz,wght%5D.ttf"
