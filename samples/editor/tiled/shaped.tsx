<?xml version="1.0" encoding="UTF-8"?>
<tileset version="1.10" tiledversion="1.10.2" name="shaped" tilewidth="16" tileheight="16" tilecount="2" columns="2">
 <image source="tiles.png" width="32" height="16"/>
 <tile id="0">
  <objectgroup draworder="index" id="2">
   <object id="1" x="0" y="0" width="16" height="8"/>
   <object id="2" x="2" y="10" width="4" height="4">
    <ellipse/>
   </object>
  </objectgroup>
 </tile>
 <tile id="1">
  <objectgroup draworder="index" id="3">
   <object id="3" x="0" y="16">
    <polygon points="0,0 16,0 16,-16"/>
   </object>
   <object id="4" x="0" y="0">
    <polyline points="0,0 8,4 16,0"/>
   </object>
  </objectgroup>
 </tile>
</tileset>
