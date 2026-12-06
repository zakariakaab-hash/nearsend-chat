#!/usr/bin/env python3
"""Texts drawn into the 1.0.3 store pictures, in every language, and one way to draw them.

S3D:    pictures 1 and 2 (the 3D phone scene, proposal_3d.py).
HOP:    the hop card on picture 3 (extras.py).
BADGES: the trust badges on picture 6 (extras.py).
The headlines and sublines of every picture are in headlines.tsv (English in compose5.EN_NEW).

render(lang, jobs) draws each text as its own transparent image: Pillow for Latin and Cyrillic, Core Text for Arabic
(Pillow here cannot join Arabic letters), Japanese and Chinese. Every image has 8 px around the line box, so a text
whose top should be at y goes at y - 8, as Pillow's own d.text((x, y)) would put it.
"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import compose4 as c  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402

IMPACT = "/System/Library/Fonts/Supplemental/Impact.ttf"   # Anton has no Cyrillic
CT_FONTS = {   # role -> PostScript name, for the languages Core Text draws
    "ar": {"display": "GeezaPro-Bold", "bold": "GeezaPro-Bold", "semibold": "GeezaPro-Bold", "medium": "GeezaPro", "regular": "GeezaPro"},
    "ja": {"display": "HiraginoSans-W8", "bold": "HiraginoSans-W7", "semibold": "HiraginoSans-W6", "medium": "HiraginoSans-W5", "regular": "HiraginoSans-W4"},
    "zh-Hans": {"display": "HiraginoSansGB-W6", "bold": "HiraginoSansGB-W6", "semibold": "HiraginoSansGB-W6", "medium": "HiraginoSansGB-W3", "regular": "HiraginoSansGB-W3"},
}
DISPLAY_SCALE = {"ar": 0.78, "ja": 0.70, "zh-Hans": 0.72, "ru": 0.92}   # same as compose5.FONTS
TEXT_SCALE = {"ar": 0.95, "ja": 0.92, "zh-Hans": 0.95}
WEIGHT = {"bold": "Bold", "semibold": "Semibold", "medium": "Medium", "regular": "Regular"}


def _pil(lang, text, role, size, color):
    if role == "display":
        f = ImageFont.truetype(IMPACT if lang == "ru" else c.ANTON, size)
    else:
        f = c.sf(size, WEIGHT[role])
    asc, desc = f.getmetrics()
    w = math.ceil(ImageDraw.Draw(Image.new("RGB", (1, 1))).textlength(text, font=f))
    im = Image.new("RGBA", (w + 16, asc + desc + 16), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((8, 8), text, font=f, fill=tuple(color))
    return im


def render(lang, jobs):
    """jobs: [(key, text, role, size, colour)], role one of display (the headline font), bold, semibold, medium, regular.
    Returns {key: RGBA image}."""
    import compose5 as c5
    out, ct = {}, []
    for key, text, role, size, color in jobs:
        k = DISPLAY_SCALE.get(lang, 1) if role == "display" else TEXT_SCALE.get(lang, 1)
        size = int(round(size * k))
        if lang in CT_FONTS:
            if lang == "ar":
                text = "\u200f" + text                   # reads right to left even when it starts with a Latin word
            ct.append((key, text, CT_FONTS[lang][role], size, tuple(color)))
        else:
            out[key] = _pil(lang, text, role, size, color)
    out.update(c5.core_text(ct))
    return out


def fit(im, maxw):
    """Shrinks a text image to maxw wide, keeping its shape."""
    if im.width <= maxw:
        return im
    k = maxw / im.width
    return im.resize((maxw, max(1, int(im.height * k))), Image.LANCZOS)


def ink(im):
    """The drawn part of a text image: (left, top, right, bottom)."""
    return im.getchannel("A").getbbox() or (0, 0, im.width, im.height)


# Pictures 1 and 2. h2a is the plain start of headline line 2 (may be empty), h2b the highlighted end.
# words: three bold words, the middle one highlighted.
S3D = {
    "en": dict(h1="NO SIGNAL.", h2a="STILL", h2b="TOGETHER.", sub1="Chat with friends nearby.", sub2="No signal or SIM needed.",
               bars="0 BARS", bars1="of signal needed.", bars2="Phone to phone", bars3="over Bluetooth.",
               nn="NOT NEEDED", items=("Signal", "SIM card", "Account", "Servers"), good="Encrypted and free",
               ct="A simple concept", words=("NEARBY.", "OFFLINE.", "PRIVATE.")),
    "sv": dict(h1="INGEN TÄCKNING.", h2a="ÄNDÅ", h2b="TILLSAMMANS.", sub1="Chatta med vänner i närheten.", sub2="Ingen täckning eller SIM behövs.",
               bars="0 STRECK", bars1="täckning behövs.", bars2="Telefon till telefon", bars3="via Bluetooth.",
               nn="BEHÖVS INTE", items=("Täckning", "SIM-kort", "Konto", "Servrar"), good="Krypterat och gratis",
               ct="En enkel idé", words=("NÄRA.", "OFFLINE.", "PRIVAT.")),
    "es": dict(h1="SIN SEÑAL.", h2a="SIEMPRE", h2b="JUNTOS.", sub1="Chatea con amigos cercanos.", sub2="Sin señal ni SIM.",
               bars="0 BARRAS", bars1="de señal necesarias.", bars2="De teléfono a teléfono", bars3="por Bluetooth.",
               nn="NO HACE FALTA", items=("Señal", "Tarjeta SIM", "Cuenta", "Servidores"), good="Cifrado y gratis",
               ct="Una idea sencilla", words=("CERCA.", "SIN RED.", "PRIVADO.")),
    "fr": dict(h1="PAS DE RÉSEAU.", h2a="TOUJOURS", h2b="ENSEMBLE.", sub1="Discutez avec vos amis à proximité.", sub2="Sans réseau ni SIM.",
               bars="0 BARRE", bars1="de réseau nécessaire.", bars2="De téléphone à téléphone", bars3="par Bluetooth.",
               nn="PAS BESOIN DE", items=("Réseau", "Carte SIM", "Compte", "Serveurs"), good="Chiffré et gratuit",
               ct="Un concept simple", words=("PROCHE.", "HORS LIGNE.", "PRIVÉ.")),
    "de": dict(h1="KEIN NETZ.", h2a="TROTZDEM", h2b="ZUSAMMEN.", sub1="Chatte mit Freunden in der Nähe.", sub2="Ohne Netz oder SIM.",
               bars="0 BALKEN", bars1="Netz nötig.", bars2="Von Telefon zu Telefon", bars3="per Bluetooth.",
               nn="NICHT NÖTIG", items=("Netz", "SIM-Karte", "Konto", "Server"), good="Verschlüsselt und gratis",
               ct="Ein einfaches Prinzip", words=("NAH.", "OFFLINE.", "PRIVAT.")),
    "pt": dict(h1="SEM SINAL.", h2a="AINDA", h2b="JUNTOS.", sub1="Converse com amigos por perto.", sub2="Sem sinal nem chip.",
               bars="0 BARRAS", bars1="de sinal necessárias.", bars2="De telefone para telefone", bars3="por Bluetooth.",
               nn="NÃO PRECISA", items=("Sinal", "Chip", "Conta", "Servidores"), good="Criptografado e grátis",
               ct="Uma ideia simples", words=("PERTO.", "OFFLINE.", "PRIVADO.")),
    "it": dict(h1="NESSUN SEGNALE.", h2a="SEMPRE", h2b="INSIEME.", sub1="Chatta con gli amici vicini.", sub2="Senza segnale né SIM.",
               bars="0 TACCHE", bars1="di segnale necessarie.", bars2="Da telefono a telefono", bars3="via Bluetooth.",
               nn="NON SERVONO", items=("Segnale", "SIM", "Account", "Server"), good="Cifrato e gratuito",
               ct="Un'idea semplice", words=("VICINO.", "OFFLINE.", "PRIVATO.")),
    "ar": dict(h1="لا إشارة.", h2a="ومع ذلك", h2b="معًا.", sub1="تحدّث مع أصدقائك القريبين.", sub2="دون إشارة أو شريحة SIM.",
               bars="0 إشارة", bars1="لا حاجة إلى شبكة.", bars2="من هاتف إلى هاتف", bars3="عبر البلوتوث.",
               nn="لا حاجة إلى", items=("إشارة", "شريحة SIM", "حساب", "خوادم"), good="مشفّر ومجاني",
               ct="فكرة بسيطة", words=("قريب.", "دون اتصال.", "خاص.")),
    "tr": dict(h1="SİNYAL YOK.", h2a="YİNE DE", h2b="BİRLİKTE.", sub1="Yakındaki arkadaşlarınla sohbet et.", sub2="Sinyal ya da SIM gerekmez.",
               bars="0 ÇUBUK", bars1="sinyal yeterli.", bars2="Telefondan telefona", bars3="Bluetooth ile.",
               nn="GEREKMEZ", items=("Sinyal", "SIM kart", "Hesap", "Sunucu"), good="Şifreli ve ücretsiz",
               ct="Basit bir fikir", words=("YAKIN.", "ÇEVRİMDIŞI.", "GİZLİ.")),
    "ru": dict(h1="НЕТ СЕТИ.", h2a="ВСЁ РАВНО", h2b="ВМЕСТЕ.", sub1="Общайтесь с друзьями рядом.", sub2="Без сети и SIM-карты.",
               bars="0 ДЕЛЕНИЙ", bars1="сигнала достаточно.", bars2="С телефона на телефон", bars3="по Bluetooth.",
               nn="НЕ НУЖНЫ", items=("Сеть", "SIM-карта", "Аккаунт", "Серверы"), good="Шифрование, бесплатно",
               ct="Простая идея", words=("РЯДОМ.", "БЕЗ СЕТИ.", "ПРИВАТНО.")),
    "zh-Hans": dict(h1="没有信号，", h2a="依然", h2b="相连。", sub1="和附近的朋友聊天。", sub2="无需信号或 SIM 卡。",
                    bars="0 格", bars1="信号就够了。", bars2="手机直连手机", bars3="通过蓝牙。",
                    nn="统统不需要", items=("信号", "SIM 卡", "账号", "服务器"), good="加密且免费",
                    ct="简单的理念", words=("近距离。", "离线。", "私密。")),
    "ja": dict(h1="圏外でも、", h2a="", h2b="つながる。", sub1="近くの友だちとチャット。", sub2="電波もSIMも不要。",
               bars="アンテナ0本", bars1="でもOK。", bars2="スマホからスマホへ", bars3="Bluetoothで。",
               nn="必要なし", items=("電波", "SIMカード", "アカウント", "サーバー"), good="暗号化、しかも無料",
               ct="シンプルな考え方", words=("近くで。", "オフラインで。", "プライベートに。")),
}

# Picture 3: title, the three names, what each does. Erik and Noor are the app's demo names in every language.
HOP = {
    "en": ("Noor is out of your range", ("You", "Erik", "Noor"), ("sends", "passes it on", "receives")),
    "sv": ("Noor är utom räckhåll", ("Du", "Erik", "Noor"), ("skickar", "skickar vidare", "tar emot")),
    "es": ("Noor está fuera de tu alcance", ("Tú", "Erik", "Noor"), ("envía", "lo pasa", "lo recibe")),
    "fr": ("Noor est hors de portée", ("Vous", "Erik", "Noor"), ("envoie", "transmet", "reçoit")),
    "de": ("Noor ist außer Reichweite", ("Du", "Erik", "Noor"), ("sendet", "gibt weiter", "empfängt")),
    "pt": ("Noor está fora do seu alcance", ("Você", "Erik", "Noor"), ("envia", "repassa", "recebe")),
    "it": ("Noor è fuori portata", ("Tu", "Erik", "Noor"), ("invia", "inoltra", "riceve")),
    "ar": ("Noor خارج نطاقك", ("أنت", "Erik", "Noor"), ("ترسل", "ينقلها", "تستلم")),
    "tr": ("Noor menzilinin dışında", ("Sen", "Erik", "Noor"), ("gönderir", "iletir", "alır")),
    "ru": ("Noor вне зоны досягаемости", ("Вы", "Erik", "Noor"), ("отправляет", "передаёт", "получает")),
    "zh-Hans": ("Noor 不在你的范围内", ("你", "Erik", "Noor"), ("发送", "转交", "接收")),
    "ja": ("Noorは圏外にいます", ("あなた", "Erik", "Noor"), ("送信", "中継", "受信")),
}

# Picture 6: trust badges under the subline (what the App Store privacy label also says).
BADGES = {
    "en": ("No phone number", "No ads", "No tracking", "Data not collected"),
    "sv": ("Inget telefonnummer", "Ingen reklam", "Ingen spårning", "Ingen data samlas in"),
    "es": ("Sin número de teléfono", "Sin anuncios", "Sin rastreo", "No recopila datos"),
    "fr": ("Pas de numéro", "Pas de pub", "Pas de pistage", "Aucune donnée collectée"),
    "de": ("Keine Telefonnummer", "Keine Werbung", "Kein Tracking", "Keine Datenerfassung"),
    "pt": ("Sem número de telefone", "Sem anúncios", "Sem rastreamento", "Nenhum dado coletado"),
    "it": ("Nessun numero", "Niente pubblicità", "Nessun tracciamento", "Nessun dato raccolto"),
    "ar": ("دون رقم هاتف", "دون إعلانات", "دون تتبع", "لا تُجمع بيانات"),
    "tr": ("Telefon numarası yok", "Reklam yok", "Takip yok", "Veri toplanmaz"),
    "ru": ("Без номера телефона", "Без рекламы", "Без слежки", "Данные не собираются"),
    "zh-Hans": ("无需手机号", "无广告", "无追踪", "不收集数据"),
    "ja": ("電話番号不要", "広告なし", "トラッキングなし", "データ収集なし"),
}
