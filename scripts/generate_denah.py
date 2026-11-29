import shutil
import subprocess
import tempfile
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TMP_DIR = Path(tempfile.gettempdir())
HTML_PATH = TMP_DIR / "pharma_denah.html"
RAW_PNG = TMP_DIR / "pharma_denah_raw.png"
OUT_PNG = TMP_DIR / "pharma_denah_out.png"

SVG = r'''<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8" />
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body {
    width: 1700px;
    height: 1040px;
    background: #FFFFFF;
    font-family: 'Segoe UI', Arial, sans-serif;
    overflow: hidden;
  }
</style>
</head>
<body>
<svg xmlns="http://www.w3.org/2000/svg" width="1700" height="1040" viewBox="0 0 1700 1040">
  <defs>
    <filter id="badgeShadow" x="-15%" y="-15%" width="130%" height="130%">
      <feDropShadow dx="0" dy="1.5" stdDeviation="1.5" flood-color="#0F172A" flood-opacity="0.16"/>
    </filter>
    <linearGradient id="pirDiagGrad" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#F59E0B" stop-opacity="0.34"/>
      <stop offset="100%" stop-color="#F59E0B" stop-opacity="0.08"/>
    </linearGradient>
    <linearGradient id="usLeftGrad" x1="100%" y1="50%" x2="0%" y2="50%">
      <stop offset="0%" stop-color="#10B981" stop-opacity="0.34"/>
      <stop offset="100%" stop-color="#10B981" stop-opacity="0.08"/>
    </linearGradient>
  </defs>

  <rect width="1700" height="1040" fill="#FFFFFF"/>

  <text x="650" y="34" text-anchor="middle" font-size="13" font-weight="700" fill="#64748B" letter-spacing="1.2">AREA LUAR BELAKANG (BOX ESP32 DEVICE 1)</text>
  <text x="650" y="974" text-anchor="middle" font-size="13" font-weight="700" fill="#64748B" letter-spacing="1.2">AREA LUAR DEPAN (PINTU, INDIKATOR &amp; BOX ESP32 DEVICE 2)</text>

  <!-- Dimension Rulers -->
  <line x1="68" y1="108" x2="68" y2="856" stroke="#334155" stroke-width="1.8"/>
  <line x1="58" y1="108" x2="78" y2="108" stroke="#334155" stroke-width="1.8"/>
  <line x1="58" y1="856" x2="78" y2="856" stroke="#334155" stroke-width="1.8"/>
  <text x="48" y="482" text-anchor="middle" font-size="16" font-weight="700" fill="#1E293B" transform="rotate(-90 48 482)">8 m</text>

  <line x1="120" y1="1000" x2="1180" y2="1000" stroke="#334155" stroke-width="1.8"/>
  <line x1="120" y1="990" x2="120" y2="1010" stroke="#334155" stroke-width="1.8"/>
  <line x1="1180" y1="990" x2="1180" y2="1010" stroke="#334155" stroke-width="1.8"/>
  <text x="650" y="1025" text-anchor="middle" font-size="16" font-weight="700" fill="#1E293B">12 m</text>

  <!-- Main Single Rectangular Room Interior -->
  <rect x="120" y="108" width="1060" height="748" fill="#F8FAFC"/>

  <!-- Zona UV-C dashed boundary -->
  <rect x="140" y="126" width="1016" height="708" rx="4"
        fill="none" stroke="#F97316" stroke-width="2.4" stroke-dasharray="10,7"/>
  <rect x="156" y="796" width="96" height="24" rx="4" fill="#FFF7ED" stroke="#FDBA74" stroke-width="1"/>
  <text x="204" y="813" text-anchor="middle" font-size="12.5" font-weight="800" fill="#EA580C">ZONA UV-C</text>

  <!-- PIR Detection Cone (miring dari belakang pintu menuju PINTU UTAMA) -->
  <path d="M 425,738 L 626,804 A 150,150 0 0,1 516,844 Z" fill="url(#pirDiagGrad)" stroke="#F59E0B" stroke-width="1.4" stroke-dasharray="5,4" stroke-opacity="0.72"/>

  <!-- HC-SR04 Ultrasonic Beam: tepat dari modul sensor di dinding dalam kanan (1158,352) menembak ke KIRI ke rak R1 (1060) -->
  <polygon points="1158,352 1060,294 1060,410" fill="url(#usLeftGrad)" stroke="#10B981" stroke-width="1.3" stroke-dasharray="4,3" stroke-opacity="0.72"/>

  <!-- Vaccine Racks (L2-L3 kiri, M1-M8 tengah 4x2 simetris, R1 kanan) -->
  <g fill="#E2E8F0" stroke="#94A3B8" stroke-width="1.8">
    <rect x="156" y="268" width="60" height="168" rx="4"/>
    <rect x="156" y="512" width="60" height="168" rx="4"/>

    <rect x="304" y="268" width="66" height="168" rx="4"/>
    <rect x="304" y="512" width="66" height="168" rx="4"/>

    <rect x="458" y="268" width="66" height="168" rx="4"/>
    <rect x="458" y="512" width="66" height="168" rx="4"/>

    <rect x="612" y="268" width="66" height="168" rx="4"/>
    <rect x="612" y="512" width="66" height="168" rx="4"/>

    <rect x="766" y="268" width="66" height="168" rx="4"/>
    <rect x="766" y="512" width="66" height="168" rx="4"/>

    <rect x="996" y="268" width="64" height="168" rx="4"/>
  </g>
  <g font-size="15" font-weight="800" fill="#1E293B" text-anchor="middle">
    <text x="186" y="357">L2</text>
    <text x="186" y="601">L3</text>
    <text x="337" y="357">M2</text>
    <text x="337" y="601">M1</text>
    <text x="491" y="357">M4</text>
    <text x="491" y="601">M3</text>
    <text x="645" y="357">M6</text>
    <text x="645" y="601">M5</text>
    <text x="799" y="357">M8</text>
    <text x="799" y="601">M7</text>
    <text x="1028" y="357">R1</text>
  </g>

  <!-- Ceiling UV-C Lamps (bus berhenti persis di tepi dalam masing-masing unit lampu, tidak menembus kotak) -->
  <polyline points="478,226 658,226" fill="none" stroke="#9333EA" stroke-width="1.8" stroke-dasharray="4,3" stroke-opacity="0.78"/>
  <polyline points="478,472 658,472" fill="none" stroke="#9333EA" stroke-width="1.8" stroke-dasharray="4,3" stroke-opacity="0.78"/>
  <line x1="568" y1="226" x2="568" y2="472" stroke="#9333EA" stroke-width="1.8" stroke-dasharray="4,3" stroke-opacity="0.78"/>
  <g fill="#E9D5FF" stroke="#7E22CE" stroke-width="2" stroke-dasharray="6,4">
    <rect x="364" y="215" width="114" height="22" rx="4"/>
    <rect x="658" y="215" width="114" height="22" rx="4"/>
    <rect x="364" y="461" width="114" height="22" rx="4"/>
    <rect x="658" y="461" width="114" height="22" rx="4"/>
  </g>

  <!-- Outer Walls -->
  <rect x="120" y="108" width="1060" height="748" fill="none" stroke="#2B3A42" stroke-width="16"/>

  <!-- Main Door Opening & Door Leaf -->
  <rect x="492" y="846" width="144" height="22" fill="#FFFFFF"/>
  <rect x="492" y="850" width="144" height="12" rx="2" fill="#1E40AF"/>
  <text x="564" y="892" text-anchor="middle" font-size="14.5" font-weight="800" fill="#1E40AF">PINTU UTAMA</text>

  <!-- Exterior Indicator Strip (Merah kiri, Hijau kanan, jelas) -->
  <rect x="672" y="864" width="48" height="18" rx="4" fill="#1E293B"/>
  <circle cx="685" cy="873" r="5.2" fill="#EF4444"/>
  <circle cx="707" cy="873" r="5.2" fill="#22C55E"/>

  <!-- ==================== CASING HITAM BOX ESP32 DEVICE 1 & 2 ==================== -->
  <line x1="595" y1="100" x2="595" y2="118" stroke="#111827" stroke-width="3"/>
  <g filter="url(#badgeShadow)">
    <rect x="520" y="64" width="150" height="36" rx="6" fill="#111827" stroke="#374151" stroke-width="2"/>
    <rect x="530" y="72" width="16" height="20" rx="2" fill="#374151" stroke="#9CA3AF" stroke-width="1"/>
    <circle cx="655" cy="76" r="3" fill="#22C55E"/>
    <text x="600" y="86" text-anchor="middle" font-size="12" font-weight="800" fill="#F9FAFB">BOX ESP32 D1</text>
  </g>

  <line x1="900" y1="848" x2="900" y2="864" stroke="#111827" stroke-width="3"/>
  <g filter="url(#badgeShadow)">
    <rect x="825" y="864" width="150" height="36" rx="6" fill="#111827" stroke="#374151" stroke-width="2"/>
    <rect x="835" y="872" width="16" height="20" rx="2" fill="#374151" stroke="#9CA3AF" stroke-width="1"/>
    <circle cx="960" cy="876" r="3" fill="#3B82F6"/>
    <text x="905" y="886" text-anchor="middle" font-size="12" font-weight="800" fill="#F9FAFB">BOX ESP32 D2</text>
  </g>

  <!-- ==================== HARDWARE NODES ==================== -->
  <!-- DEVICE 1 (DALAM RUANGAN): T1 -> G1 -> L1 -> F1 -> PM -> B1 -->
  <line x1="356" y1="154" x2="356" y2="118" stroke="#1D4ED8" stroke-width="2.2"/>
  <circle cx="356" cy="118" r="4" fill="#1D4ED8"/>
  <g filter="url(#badgeShadow)">
    <circle cx="356" cy="158" r="20" fill="#1D4ED8"/>
    <rect x="350" y="147" width="4.5" height="13" rx="2" fill="#FFFFFF"/>
    <circle cx="352.2" cy="162" r="4" fill="#FFFFFF"/>
    <path d="M361,152 C361,152 365,157 365,160 A 4,4 0 1,1 357,160 C357,157 361,152 361,152 Z" fill="#93C5FD"/>
    <rect x="366" y="164" width="23" height="15" rx="5" fill="#1E40AF" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="377.5" y="175" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">T1</text>
  </g>

  <line x1="485" y1="154" x2="485" y2="118" stroke="#16A34A" stroke-width="2.2"/>
  <circle cx="485" cy="118" r="4" fill="#16A34A"/>
  <g filter="url(#badgeShadow)">
    <circle cx="485" cy="158" r="20" fill="#16A34A"/>
    <path d="M478,165 C475,159 481,155 478,150 M485,165 C482,159 488,155 485,150 M492,165 C489,159 495,155 492,150"
          fill="none" stroke="#FFFFFF" stroke-width="2.2" stroke-linecap="round"/>
    <rect x="495" y="164" width="23" height="15" rx="5" fill="#15803D" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="506.5" y="175" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">G1</text>
  </g>

  <line x1="595" y1="154" x2="595" y2="118" stroke="#16A34A" stroke-width="2.2"/>
  <circle cx="595" cy="118" r="4" fill="#16A34A"/>
  <g filter="url(#badgeShadow)">
    <circle cx="595" cy="158" r="20" fill="#16A34A"/>
    <circle cx="595" cy="158" r="5.5" fill="#FFFFFF"/>
    <path d="M595,147 V150 M595,166 V169 M584,158 H587 M603,158 H606 M587.5,150.5 L589.5,152.5 M600.5,163.5 L602.5,165.5 M602.5,150.5 L600.5,152.5 M589.5,163.5 L587.5,165.5"
          stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
    <rect x="605" y="164" width="22" height="15" rx="5" fill="#15803D" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="616" y="175" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">L1</text>
  </g>

  <line x1="705" y1="154" x2="705" y2="118" stroke="#0D9488" stroke-width="2.2"/>
  <circle cx="705" cy="118" r="4" fill="#0D9488"/>
  <g filter="url(#badgeShadow)">
    <circle cx="705" cy="158" r="20" fill="#0D9488"/>
    <circle cx="705" cy="158" r="2.8" fill="#FFFFFF"/>
    <path d="M705,155 C702,148 709,145 711,150 C712,154 707,156 705,155 Z
             M707,160 C714,158 716,164 711,166 C707,167 706,162 707,160 Z
             M702,159 C698,165 693,162 696,157 C698,154 701,156 702,159 Z" fill="#FFFFFF"/>
    <rect x="715" y="164" width="22" height="15" rx="5" fill="#0F766E" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="726" y="175" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">F1</text>
  </g>

  <line x1="990" y1="154" x2="990" y2="118" stroke="#0284C7" stroke-width="2.2"/>
  <circle cx="990" cy="118" r="4" fill="#0284C7"/>
  <g filter="url(#badgeShadow)">
    <circle cx="990" cy="162" r="20" fill="#0284C7"/>
    <path d="M990,150 C990,150 998,159 998,165 A 8,8 0 1,1 982,165 C982,159 990,150 990,150 Z" fill="#FFFFFF"/>
    <rect x="999" y="169" width="25" height="15" rx="5" fill="#0369A1" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="1011.5" y="180" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">PM</text>
  </g>

  <line x1="1095" y1="154" x2="1095" y2="118" stroke="#DC2626" stroke-width="2.2"/>
  <circle cx="1095" cy="118" r="4" fill="#DC2626"/>
  <g filter="url(#badgeShadow)">
    <circle cx="1095" cy="162" r="20" fill="#DC2626"/>
    <path d="M1087,159 H1091 L1097,153 V171 L1091,165 H1087 Z" fill="#FFFFFF"/>
    <path d="M1101,157 A 6,6 0 0,1 1101,167" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round"/>
    <rect x="1104" y="169" width="23" height="15" rx="5" fill="#B91C1C" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="1115.5" y="180" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">B1</text>
  </g>

  <!-- DEVICE 2 -->
  <g filter="url(#badgeShadow)">
    <circle cx="568" cy="352" r="20" fill="#7E22CE"/>
    <circle cx="568" cy="352" r="6" fill="#FFFFFF"/>
    <path d="M568,340 V343 M568,361 V364 M556,352 H559 M577,352 H580 M560,344 L562,346 M574,358 L576,360 M576,344 L574,346 M562,358 L560,360"
          stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
    <rect x="556" y="368" width="24" height="15" rx="5" fill="#6B21A8" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="568" y="379" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">UV</text>
  </g>

  <!-- H1: Blok sensor hijau menempel FLUSH di dinding dalam kanan (1158..1172), kabel di dalam zona (x=1134) sehingga tidak menimpa garis oranye x=1156 -->
  <rect x="1158" y="343" width="14" height="18" rx="2" fill="#16A34A"/>
  <polyline points="1112,482 1134,482 1134,356 1158,356" fill="none" stroke="#16A34A" stroke-width="2.2"/>
  <g filter="url(#badgeShadow)">
    <circle cx="1096" cy="482" r="20" fill="#16A34A"/>
    <circle cx="1103" cy="482" r="3" fill="#FFFFFF"/>
    <path d="M1097,476 A 7,7 0 0,0 1097,488 M1092,472 A 12,12 0 0,0 1092,492"
          fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round"/>
    <rect x="1105" y="489" width="23" height="15" rx="5" fill="#15803D" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="1116.5" y="500" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">H1</text>
  </g>

  <!-- K1: Sensor PIR di belakang pintu (425, 738) menghadap miring ke PINTU UTAMA -->
  <line x1="378" y1="738" x2="425" y2="738" stroke="#EA580C" stroke-width="2.4"/>
  <rect x="418" y="730" width="14" height="14" rx="3" fill="#EA580C" transform="rotate(32 425 738)"/>
  <g filter="url(#badgeShadow)">
    <circle cx="358" cy="738" r="20" fill="#EA580C"/>
    <circle cx="356" cy="730" r="3" fill="#FFFFFF"/>
    <path d="M356,734 V742 M351,737 L361,737 M356,742 L351,748 M356,742 L361,748" stroke="#FFFFFF" stroke-width="1.9" stroke-linecap="round"/>
    <path d="M365,732 A 6,6 0 0,1 365,743" fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round"/>
    <rect x="346" y="755" width="23" height="15" rx="5" fill="#C2410C" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="357.5" y="766" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">K1</text>
  </g>

  <!-- K2: Reed Switch di kusen kanan Pintu Utama -->
  <line x1="634" y1="846" x2="674" y2="790" stroke="#EA580C" stroke-width="2.2"/>
  <circle cx="634" cy="846" r="4.5" fill="#EA580C"/>
  <g filter="url(#badgeShadow)">
    <circle cx="685" cy="774" r="20" fill="#EA580C"/>
    <path d="M679,769 V777 A 6,6 0 0,0 691,777 V769" fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="butt"/>
    <rect x="677.5" y="765" width="3" height="4" fill="#FED7AA"/>
    <rect x="689.5" y="765" width="3" height="4" fill="#FED7AA"/>
    <rect x="695" y="781" width="23" height="15" rx="5" fill="#C2410C" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="706.5" y="792" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">K2</text>
  </g>

  <!-- I1: LED RGB luar pintu -->
  <line x1="696" y1="882" x2="696" y2="904" stroke="#7C3AED" stroke-width="2.2"/>
  <g filter="url(#badgeShadow)">
    <circle cx="696" cy="924" r="20" fill="#7C3AED"/>
    <circle cx="696" cy="921" r="5.5" fill="#22C55E" stroke="#FFFFFF" stroke-width="1.8"/>
    <line x1="693" y1="928" x2="693" y2="934" stroke="#FFFFFF" stroke-width="2"/>
    <line x1="699" y1="928" x2="699" y2="934" stroke="#FFFFFF" stroke-width="2"/>
    <rect x="706" y="931" width="20" height="15" rx="5" fill="#5B21B6" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="716" y="942" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">I1</text>
  </g>

  <!-- B2: Buzzer D2 luar pintu -->
  <line x1="762" y1="864" x2="762" y2="904" stroke="#DC2626" stroke-width="2.2"/>
  <circle cx="762" cy="864" r="4" fill="#DC2626"/>
  <g filter="url(#badgeShadow)">
    <circle cx="762" cy="924" r="20" fill="#DC2626"/>
    <path d="M754,921 H758 L764,915 V933 L758,927 H754 Z" fill="#FFFFFF"/>
    <path d="M768,919 A 6,6 0 0,1 768,929" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linecap="round"/>
    <rect x="772" y="931" width="23" height="15" rx="5" fill="#B91C1C" stroke="#FFFFFF" stroke-width="1.5"/>
    <text x="783.5" y="942" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">B2</text>
  </g>

  <!-- RIGHT LEGEND PANEL -->
  <line x1="1218" y1="36" x2="1218" y2="1004" stroke="#E2E8F0" stroke-width="2"/>

  <text x="1244" y="62" font-size="22" font-weight="800" fill="#0F172A">DENAH SKEMATIK 2D</text>
  <text x="1244" y="88" font-size="14" font-weight="600" fill="#475569">Ruang Penyimpanan Vaksin • Tampak Atas</text>
  <text x="1244" y="109" font-size="13" font-weight="600" fill="#64748B">Dimensi luar ±12 × 8 m (Sesuai Hardware Aktif)</text>
  <line x1="1244" y1="124" x2="1670" y2="124" stroke="#E2E8F0" stroke-width="1.5"/>

  <text x="1244" y="152" font-size="13.5" font-weight="800" fill="#0F172A" letter-spacing="0.4">DEVICE 1 — DALAM RUANGAN (IKLIM &amp; UDARA)</text>

  <g font-size="13.5" fill="#1E293B" font-weight="600">
    <circle cx="1260" cy="178" r="13" fill="#1D4ED8"/>
    <text x="1260" y="182.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">T1</text>
    <text x="1284" y="183">DHT22 — Suhu &amp; kelembapan dalam</text>

    <circle cx="1260" cy="212" r="13" fill="#16A34A"/>
    <text x="1260" y="216.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">G1</text>
    <text x="1284" y="217">MQ-2 — Sensor asap &amp; kebocoran gas</text>

    <circle cx="1260" cy="246" r="13" fill="#16A34A"/>
    <text x="1260" y="250.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">L1</text>
    <text x="1284" y="251">LDR — Sensor intensitas cahaya</text>

    <circle cx="1260" cy="280" r="13" fill="#0D9488"/>
    <text x="1260" y="284.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">F1</text>
    <text x="1284" y="285">Exhaust Fan / Kipas DC (Relay)</text>

    <circle cx="1260" cy="314" r="13" fill="#0284C7"/>
    <text x="1260" y="318.5" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">PM</text>
    <text x="1284" y="319">Mini Water Pump darurat (Relay)</text>

    <circle cx="1260" cy="348" r="13" fill="#DC2626"/>
    <text x="1260" y="352.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">B1</text>
    <text x="1284" y="353">Buzzer D1 — Alarm suhu/asap/cahaya</text>
  </g>

  <line x1="1244" y1="374" x2="1670" y2="374" stroke="#E2E8F0" stroke-width="1.2"/>

  <text x="1244" y="400" font-size="13.5" font-weight="800" fill="#0F172A" letter-spacing="0.4">DEVICE 2 — PINTU, STERILISASI &amp; STOK</text>

  <g font-size="13.5" fill="#1E293B" font-weight="600">
    <circle cx="1260" cy="428" r="13" fill="#EA580C"/>
    <text x="1260" y="432.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">K1</text>
    <text x="1284" y="433">PIR HC-SR501 — Gerak (miring ke pintu)</text>

    <circle cx="1260" cy="462" r="13" fill="#EA580C"/>
    <text x="1260" y="466.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">K2</text>
    <text x="1284" y="467">Reed Switch — Pintu (kusen pintu)</text>

    <circle cx="1260" cy="496" r="13" fill="#16A34A"/>
    <text x="1260" y="500.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">H1</text>
    <text x="1284" y="501">Ultrasonik HC-SR04 — Pantau stok R1</text>

    <circle cx="1260" cy="530" r="13" fill="#7E22CE"/>
    <text x="1260" y="534.5" text-anchor="middle" font-size="10" font-weight="800" fill="#FFFFFF">UV</text>
    <text x="1284" y="535">Lampu UV-C (Relay) — Plafon dalam</text>

    <circle cx="1260" cy="564" r="13" fill="#7C3AED"/>
    <text x="1260" y="568.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">I1</text>
    <text x="1284" y="569">LED RGB (Merah/Hijau) — Luar pintu</text>

    <circle cx="1260" cy="598" r="13" fill="#DC2626"/>
    <text x="1260" y="602.5" text-anchor="middle" font-size="10.5" font-weight="800" fill="#FFFFFF">B2</text>
    <text x="1284" y="603">Buzzer D2 — Sirine luar pintu</text>
  </g>

  <line x1="1244" y1="624" x2="1670" y2="624" stroke="#E2E8F0" stroke-width="1.2"/>

  <text x="1244" y="650" font-size="13.5" font-weight="800" fill="#0F172A" letter-spacing="0.4">CASING HITAM BOX ESP32</text>
  <g font-size="13.5" fill="#1E293B" font-weight="600">
    <rect x="1246" y="666" width="28" height="20" rx="4" fill="#111827" stroke="#374151" stroke-width="1.5"/>
    <text x="1260" y="680" text-anchor="middle" font-size="9.5" font-weight="800" fill="#22C55E">D1</text>
    <text x="1284" y="681">Box ESP32 Device 1 (Luar dinding belakang)</text>

    <rect x="1246" y="698" width="28" height="20" rx="4" fill="#111827" stroke="#374151" stroke-width="1.5"/>
    <text x="1260" y="712" text-anchor="middle" font-size="9.5" font-weight="800" fill="#60A5FA">D2</text>
    <text x="1284" y="713">Box ESP32 Device 2 (Luar dinding depan)</text>
  </g>

  <line x1="1244" y1="734" x2="1670" y2="734" stroke="#E2E8F0" stroke-width="1.2"/>

  <text x="1244" y="760" font-size="13.5" font-weight="800" fill="#0F172A" letter-spacing="0.4">SIMBOL AREA &amp; RAK</text>
  <g font-size="13" fill="#334155" font-weight="600">
    <rect x="1248" y="776" width="26" height="16" rx="3" fill="#E2E8F0" stroke="#94A3B8" stroke-width="1.5"/>
    <text x="1284" y="789">Rak vaksin (L2–L3 kiri, M1–M8 tengah, R1 kanan)</text>

    <rect x="1248" y="806" width="26" height="16" rx="3" fill="#E9D5FF" stroke="#7E22CE" stroke-width="1.5" stroke-dasharray="4,2"/>
    <text x="1284" y="819">Lampu UV-C (di plafon dalam)</text>

    <line x1="1248" y1="844" x2="1274" y2="844" stroke="#F97316" stroke-width="2.5" stroke-dasharray="6,3"/>
    <text x="1284" y="849">Batas zona sterilisasi UV-C</text>

    <polygon points="1248,876 1261,868 1261,884" fill="#F59E0B" fill-opacity="0.45" stroke="#F59E0B" stroke-width="1"/>
    <polygon points="1263,876 1276,868 1276,884" fill="#10B981" fill-opacity="0.45" stroke="#10B981" stroke-width="1"/>
    <text x="1284" y="881">Jangkauan PIR (oranye) / Ultrasonik (hijau)</text>

    <rect x="1248" y="904" width="26" height="10" rx="2" fill="#1E40AF"/>
    <text x="1284" y="914">Pintu utama (sensor Reed Switch)</text>
  </g>
</svg>
</body>
</html>
'''

HTML_PATH.write_text(SVG, encoding="utf-8")

chrome_candidates = [
    Path(r"C:\Program Files\Google\Chrome\Application\chrome.exe"),
    Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"),
]
browser = next((str(p) for p in chrome_candidates if p.exists()), None)
if not browser:
    raise FileNotFoundError("Chrome/Edge tidak ditemukan untuk render SVG.")

cmd = [
    browser,
    "--headless=new",
    "--disable-gpu",
    "--hide-scrollbars",
    "--window-size=1700,1040",
    f"--screenshot={RAW_PNG}",
    HTML_PATH.as_uri(),
]
subprocess.run(cmd, check=True)

im = Image.open(RAW_PNG).convert("RGB")
im.save(OUT_PNG, "PNG", optimize=True)

for target in [
    ROOT / "assets" / "images" / "denah_ruang_vaksin.png",
    ROOT / "web" / "assets" / "images" / "denah_ruang_vaksin.png",
]:
    if target.parent.exists():
        shutil.copy2(OUT_PNG, target)
        print("Updated:", target)

print("Saved:", OUT_PNG, im.size)
