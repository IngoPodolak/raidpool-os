"""Kleines nachgestelltes Programmverzeichnis für Klicktests."""
import gzip,os
r="/tmp/fh";os.makedirs(r+"/icons/128x128",exist_ok=True)
A=[("org.gimp.GIMP","GIMP","Bilder bearbeiten","Graphics"),("com.spotify.Client","Spotify","Musik hören","Audio"),("org.signal.Signal","Signal","Sicher chatten","Network"),("org.blender.Blender","Blender","3D gestalten","Graphics"),("com.obsproject.Studio","OBS Studio","Aufnehmen und streamen","AudioVideo"),("org.inkscape.Inkscape","Inkscape","Vektorgrafik","Graphics"),("com.valvesoftware.Steam","Steam","Spiele","Game"),("com.bitwarden.desktop","Bitwarden","Passwörter","Utility"),("org.kde.kdenlive","Kdenlive","Videoschnitt","Video"),("com.bambulab.BambuStudio","Bambu Studio","3D-Druck vorbereiten","Graphics")]
from PIL import Image,ImageDraw
x='<?xml version="1.0"?><components>'
for i,(d,n,s,c) in enumerate(A):
    Image.new("RGB",(128,128),(60+i*18,120,230-i*15)).save(f"{r}/icons/128x128/{d}.png")
    x+=f'<component type="desktop-application"><id>{d}</id><name>{n}</name><summary>english</summary><summary xml:lang="de">{s}</summary><categories><category>{c}</category></categories><icon type="cached" width="128">{d}.png</icon><bundle type="flatpak">app/{d}/x86_64/stable</bundle></component>'
gzip.open(r+"/appstream.xml.gz","wt").write(x+"</components>")

os.makedirs(r+"/yaml",exist_ok=True)   # dieselben Programme als Paket, dazu eines, das es nur so gibt
gzip.open(r+"/yaml/universe_Components-amd64.yml.gz","wt").write("---\nFile: DEP-11\n"+"".join(f"---\nType: desktop-application\nID: {i}\nPackage: {p}\nName:\n  C: {n}\nSummary:\n  C: english\n  de: {s}\nLaunchable:\n  desktop-id:\n  - {p}.desktop\n" for i,p,n,s in [("org.gimp.GIMP","gimp","GIMP","Bilder bearbeiten"),("org.inkscape.Inkscape","inkscape","Inkscape","Vektorgrafik"),("org.gnome.Gnumeric","gnumeric","Gnumeric","Tabellen rechnen")]))
