#!/usr/bin/env python3
"""App Store text for Nearsend in 12 languages, checked against Apple's limits, written to
docs/nearsend-chat/metadata/<locale>.md. Run: python3 scripts/store_metadata.py

Rules checked: name and subtitle at most 30 characters, keywords at most 100 UTF-8 bytes with no spaces after commas
and no term of 2 characters or fewer, promotional text at most 170 characters, description at most 4000 characters,
no keyword word repeated in the name or subtitle, no dashes used as punctuation in the text.
Every claim must match the app: see docs/nearsend-chat/app-store-audit.md.
"""
import os, re, sys

M = {}

M["en-US"] = dict(
    name="Nearsend Offline Messenger SOS",
    subtitle="Bluetooth chat, no internet",
    keywords="mesh,nearby,signal,airplane mode,festival,hiking,camping,walkie talkie,blackout,encrypted,emergency",
    promo="No signal? No problem. Message your friends nearby over Bluetooth, and other phones with the app pass it along. No internet, no account.",
    desc="""No signal? Your friends can still get your message.

At festivals, in the mountains, on a ship or in a power cut, the mobile network often gives up. Nearsend keeps your group in touch.

HOW IT WORKS
Nearsend sends messages straight from phone to phone over Bluetooth. You don't need internet, a SIM card, an account or a phone number.

MESSAGES TRAVEL FURTHER
If your friend is out of range, other phones with Nearsend pass the message along, up to 5 phones away. If nobody can reach them yet, phones nearby keep it for up to 24 hours and deliver it when they come close.

PRIVATE CHATS
Private messages are end-to-end encrypted, so the phones that pass them along can't read them. You see when a message has been delivered, and each message can be up to 2,000 characters.

GROUP CHATS
Make a group for your crew. Every message is encrypted separately for each member.

LIVE LOCATION
Lost each other in the crowd? Share where you are with one friend for 15 minutes to 1 hour, and they follow a compass arrow straight to you. It is encrypted for that friend only, and it stops by itself.

MORE YOU CAN DO
• Send photos, voice messages and small files such as a ticket
• See who is near on the radar and add friends with a QR code
• Post in the public Nearby channel (not encrypted, everyone nearby can read it)
• Send an SOS to every phone nearby, with your location if you choose
• Lock the app with Face ID
• Use it in 12 languages

MADE FOR
Festivals and concerts, hiking and camping, cruises and flights, remote places, power and network outages.
In a crisis, when phone networks are cut or overloaded, Nearsend still works between phones nearby.

GOOD TO KNOW
• Both phones need Bluetooth on and Nearsend open or running in the background. If you swipe the app away, messages wait until you open it again.
• Each phone reaches about 10 to 50 metres. Every extra phone with Nearsend helps.
• SOS only reaches phones with Nearsend nearby. It does not call emergency services. In an emergency, call your local emergency number.

PRIVACY
No ads, no accounts, no tracking and no servers. Your chats stay on your phone. Nearsend has not been independently security audited yet.

Install it before you need it, and ask your friends to do the same.""")

M["sv"] = dict(
    name="Nearsend: Chatt utan internet",
    subtitle="Meddelanden via Bluetooth",
    keywords="offline,mesh,flygplansläge,festival,vandring,camping,sos,walkie talkie,strömavbrott,krypterad",
    promo="Ingen täckning? Inga problem. Skicka meddelanden till vänner i närheten via Bluetooth, och andra telefoner med appen skickar dem vidare. Inget konto.",
    desc="""Ingen täckning? Dina vänner kan ändå få ditt meddelande.

På festivaler, i fjällen, på en båt eller vid strömavbrott slutar mobilnätet ofta att fungera. Nearsend håller ihop gänget.

SÅ FUNGERAR DET
Nearsend skickar meddelanden direkt från telefon till telefon via Bluetooth. Du behöver inget internet, inget SIM-kort, inget konto och inget telefonnummer.

MEDDELANDEN NÅR LÄNGRE
Är din vän utom räckhåll skickar andra telefoner med Nearsend meddelandet vidare, upp till 5 telefoner bort. Om ingen når fram ännu sparar telefoner i närheten det i upp till 24 timmar och lämnar fram det när de kommer nära.

PRIVATA CHATTAR
Privata meddelanden är krypterade hela vägen, så telefonerna som skickar dem vidare kan inte läsa dem. Du ser när ett meddelande har levererats.

GRUPPCHATTAR
Skapa en grupp för gänget. Varje meddelande krypteras separat för varje medlem.

MER DU KAN GÖRA
• Skicka bilder, röstmeddelanden och små filer, till exempel en biljett
• Se vem som är nära på radarn och lägg till vänner med en QR-kod
• Skriv i den öppna kanalen i närheten (inte krypterad, alla i närheten kan läsa)
• Skicka ett SOS till alla telefoner i närheten, med din plats om du vill
• Lås appen med Face ID
• Använd den på 12 språk

GJORD FÖR
Festivaler och konserter, vandring och camping, kryssningar och flyg, avlägsna platser, ström- och nätavbrott.

BRA ATT VETA
• Båda telefonerna behöver Bluetooth på och Nearsend öppen eller i bakgrunden. Om du sveper bort appen väntar meddelandena tills du öppnar den igen.
• Varje telefon når ungefär 10 till 50 meter. Varje extra telefon med Nearsend hjälper.
• SOS når bara telefoner med Nearsend i närheten. Det ringer inte larmnumret. Vid en nödsituation, ring 112.

INTEGRITET
Ingen reklam, inga konton, ingen spårning och inga servrar. Dina chattar stannar på din telefon. Nearsend har inte granskats av en oberoende säkerhetsexpert ännu.

Installera den innan du behöver den, och be dina vänner göra detsamma.""")

M["es-ES"] = dict(
    name="Nearsend: Chat sin internet",
    subtitle="Mensajería Bluetooth sin señal",
    keywords="offline,mesh,cerca,modo avión,festival,senderismo,camping,sos,walkie talkie,apagón,cifrado",
    promo="¿Sin cobertura? No pasa nada. Escribe a tus amigos cercanos por Bluetooth y otros teléfonos con la app reenvían el mensaje. Sin internet ni cuenta.",
    desc="""¿Sin cobertura? Tus amigos pueden recibir tu mensaje igualmente.

En festivales, en la montaña, en un barco o durante un apagón, la red móvil suele fallar. Nearsend mantiene a tu grupo en contacto.

CÓMO FUNCIONA
Nearsend envía mensajes directamente de teléfono a teléfono por Bluetooth. No necesitas internet, tarjeta SIM, cuenta ni número de teléfono.

LOS MENSAJES LLEGAN MÁS LEJOS
Si tu amigo está fuera de alcance, otros teléfonos con Nearsend reenvían el mensaje, hasta 5 teléfonos de distancia. Si aún nadie puede llegar a él, los teléfonos cercanos lo guardan hasta 24 horas y lo entregan cuando se acercan.

CHATS PRIVADOS
Los mensajes privados están cifrados de extremo a extremo, así que los teléfonos que los reenvían no pueden leerlos. Ves cuándo se ha entregado un mensaje.

CHATS DE GRUPO
Crea un grupo para tu gente. Cada mensaje se cifra por separado para cada miembro.

MÁS COSAS QUE PUEDES HACER
• Envía fotos, mensajes de voz y archivos pequeños, como una entrada
• Mira quién está cerca en el radar y añade amigos con un código QR
• Escribe en el canal público cercano (sin cifrar, cualquiera cerca puede leerlo)
• Envía un SOS a todos los teléfonos cercanos, con tu ubicación si quieres
• Bloquea la app con Face ID
• Úsala en 12 idiomas

PENSADA PARA
Festivales y conciertos, senderismo y acampada, cruceros y vuelos, lugares remotos, apagones y caídas de red.

BUENO SABER
• Ambos teléfonos necesitan el Bluetooth activado y Nearsend abierta o en segundo plano. Si cierras la app deslizando, los mensajes esperan hasta que la vuelvas a abrir.
• Cada teléfono llega a unos 10 a 50 metros. Cada teléfono más con Nearsend ayuda.
• El SOS solo llega a teléfonos cercanos con Nearsend. No llama a los servicios de emergencia. En una emergencia, llama al 112.

PRIVACIDAD
Sin anuncios, sin cuentas, sin rastreo y sin servidores. Tus chats se quedan en tu teléfono. Nearsend aún no ha pasado una auditoría de seguridad independiente.

Instálala antes de necesitarla y pide a tus amigos que hagan lo mismo.""")

M["fr-FR"] = dict(
    name="Nearsend : Chat hors ligne",
    subtitle="Messages Bluetooth sans réseau",
    keywords="offline,mesh,proximité,mode avion,festival,randonnée,camping,sos,talkie walkie,panne,chiffré",
    promo="Pas de réseau ? Pas de souci. Écrivez à vos amis proches par Bluetooth, et les autres téléphones avec l'app font suivre le message. Sans internet ni compte.",
    desc="""Pas de réseau ? Vos amis peuvent quand même recevoir votre message.

En festival, en montagne, sur un bateau ou pendant une coupure de courant, le réseau mobile lâche souvent. Nearsend garde votre groupe en contact.

COMMENT ÇA MARCHE
Nearsend envoie les messages directement de téléphone à téléphone par Bluetooth. Pas besoin d'internet, de carte SIM, de compte ni de numéro de téléphone.

DES MESSAGES QUI VONT PLUS LOIN
Si votre ami est hors de portée, les autres téléphones avec Nearsend font suivre le message, jusqu'à 5 téléphones plus loin. Si personne ne peut encore le joindre, les téléphones proches le gardent jusqu'à 24 heures et le remettent quand ils s'approchent.

DISCUSSIONS PRIVÉES
Les messages privés sont chiffrés de bout en bout : les téléphones qui les font suivre ne peuvent pas les lire. Vous voyez quand un message a été remis.

DISCUSSIONS DE GROUPE
Créez un groupe pour votre bande. Chaque message est chiffré séparément pour chaque membre.

ET AUSSI
• Envoyez des photos, des messages vocaux et de petits fichiers, comme un billet
• Voyez qui est proche sur le radar et ajoutez des amis avec un code QR
• Écrivez dans le canal public de proximité (non chiffré, tout le monde autour peut le lire)
• Envoyez un SOS à tous les téléphones proches, avec votre position si vous le souhaitez
• Verrouillez l'app avec Face ID
• Utilisez-la en 12 langues

PENSÉE POUR
Festivals et concerts, randonnée et camping, croisières et vols, lieux isolés, coupures de courant et de réseau.

BON À SAVOIR
• Les deux téléphones doivent avoir le Bluetooth activé et Nearsend ouverte ou en arrière-plan. Si vous fermez l'app d'un geste, les messages attendent sa réouverture.
• Chaque téléphone porte à environ 10 à 50 mètres. Chaque téléphone de plus avec Nearsend aide.
• Le SOS n'atteint que les téléphones proches avec Nearsend. Il n'appelle pas les secours. En cas d'urgence, appelez le 112.

CONFIDENTIALITÉ
Pas de publicité, pas de compte, pas de pistage, pas de serveur. Vos discussions restent sur votre téléphone. Nearsend n'a pas encore fait l'objet d'un audit de sécurité indépendant.

Installez-la avant d'en avoir besoin, et demandez à vos amis d'en faire autant.""")

M["de-DE"] = dict(
    name="Nearsend: Offline Messenger",
    subtitle="Chat per Bluetooth, ohne Netz",
    keywords="mesh,nachrichten,flugmodus,festival,wandern,camping,sos,walkie talkie,stromausfall,verschlüsselt",
    promo="Kein Netz? Kein Problem. Schreib Freunden in der Nähe per Bluetooth, und andere Telefone mit der App leiten die Nachricht weiter. Ohne Internet, ohne Konto.",
    desc="""Kein Netz? Deine Freunde bekommen deine Nachricht trotzdem.

Auf Festivals, in den Bergen, auf einem Schiff oder bei einem Stromausfall fällt das Mobilnetz oft aus. Nearsend hält deine Gruppe in Verbindung.

SO FUNKTIONIERT ES
Nearsend schickt Nachrichten direkt von Telefon zu Telefon per Bluetooth. Du brauchst kein Internet, keine SIM-Karte, kein Konto und keine Telefonnummer.

NACHRICHTEN KOMMEN WEITER
Ist dein Freund außer Reichweite, leiten andere Telefone mit Nearsend die Nachricht weiter, bis zu 5 Telefone weit. Erreicht ihn noch niemand, bewahren Telefone in der Nähe sie bis zu 24 Stunden auf und stellen sie zu, sobald sie in die Nähe kommen.

PRIVATE CHATS
Private Nachrichten sind Ende zu Ende verschlüsselt, die weiterleitenden Telefone können sie also nicht lesen. Du siehst, wann eine Nachricht zugestellt wurde.

GRUPPENCHATS
Erstelle eine Gruppe für deine Crew. Jede Nachricht wird für jedes Mitglied einzeln verschlüsselt.

MEHR MÖGLICHKEITEN
• Schicke Fotos, Sprachnachrichten und kleine Dateien wie ein Ticket
• Sieh auf dem Radar, wer in der Nähe ist, und füge Freunde per QR-Code hinzu
• Schreibe im öffentlichen Kanal in der Nähe (unverschlüsselt, alle in der Nähe können mitlesen)
• Sende ein SOS an alle Telefone in der Nähe, auf Wunsch mit deinem Standort
• Sperre die App mit Face ID
• Nutze sie in 12 Sprachen

GEMACHT FÜR
Festivals und Konzerte, Wandern und Camping, Kreuzfahrten und Flüge, abgelegene Orte, Strom- und Netzausfälle.

GUT ZU WISSEN
• Beide Telefone brauchen Bluetooth und Nearsend geöffnet oder im Hintergrund. Wischst du die App weg, warten Nachrichten, bis du sie wieder öffnest.
• Jedes Telefon reicht etwa 10 bis 50 Meter. Jedes weitere Telefon mit Nearsend hilft.
• Das SOS erreicht nur Telefone mit Nearsend in der Nähe. Es ruft keinen Notruf. Im Notfall wähle 112.

DATENSCHUTZ
Keine Werbung, keine Konten, kein Tracking und keine Server. Deine Chats bleiben auf deinem Telefon. Nearsend wurde noch nicht unabhängig auf Sicherheit geprüft.

Installiere die App, bevor du sie brauchst, und bitte deine Freunde, dasselbe zu tun.""")

M["pt-PT"] = dict(
    name="Nearsend: Chat sem internet",
    subtitle="Mensagens Bluetooth sem rede",
    keywords="offline,mesh,perto,modo de voo,festival,caminhada,campismo,sos,walkie talkie,apagão,encriptado",
    promo="Sem rede? Sem problema. Escreva aos amigos por perto via Bluetooth, e outros telefones com a app passam a mensagem. Sem internet, sem conta.",
    desc="""Sem rede? Os seus amigos recebem a sua mensagem na mesma.

Em festivais, na montanha, num barco ou durante um apagão, a rede móvel falha muitas vezes. O Nearsend mantém o seu grupo em contacto.

COMO FUNCIONA
O Nearsend envia mensagens diretamente de telefone para telefone por Bluetooth. Não precisa de internet, cartão SIM, conta nem número de telefone.

MENSAGENS QUE VÃO MAIS LONGE
Se o seu amigo estiver fora de alcance, outros telefones com o Nearsend passam a mensagem, até 5 telefones de distância. Se ninguém o conseguir alcançar ainda, os telefones por perto guardam-na até 24 horas e entregam-na quando se aproximam.

CONVERSAS PRIVADAS
As mensagens privadas são encriptadas ponto a ponto, por isso os telefones que as passam não as conseguem ler. Vê quando uma mensagem foi entregue.

CONVERSAS DE GRUPO
Crie um grupo para a sua malta. Cada mensagem é encriptada separadamente para cada membro.

MAIS FUNCIONALIDADES
• Envie fotos, mensagens de voz e ficheiros pequenos, como um bilhete
• Veja quem está perto no radar e adicione amigos com um código QR
• Escreva no canal público próximo (não encriptado, todos por perto podem ler)
• Envie um SOS a todos os telefones por perto, com a sua localização se quiser
• Bloqueie a app com o Face ID
• Use-a em 12 idiomas

FEITO PARA
Festivais e concertos, caminhadas e campismo, cruzeiros e voos, locais remotos, falhas de energia e de rede.

BOM SABER
• Os dois telefones precisam do Bluetooth ligado e do Nearsend aberto ou em segundo plano. Se fechar a app deslizando, as mensagens esperam até a voltar a abrir.
• Cada telefone chega a cerca de 10 a 50 metros. Cada telefone extra com o Nearsend ajuda.
• O SOS só chega a telefones com o Nearsend por perto. Não liga para os serviços de emergência. Numa emergência, ligue 112.

PRIVACIDADE
Sem anúncios, sem contas, sem rastreio e sem servidores. As suas conversas ficam no seu telefone. O Nearsend ainda não teve uma auditoria de segurança independente.

Instale-o antes de precisar e peça aos seus amigos que façam o mesmo.""")

M["it"] = dict(
    name="Nearsend: Chat senza internet",
    subtitle="Messaggi Bluetooth senza rete",
    keywords="offline,mesh,vicino,modalità aereo,festival,trekking,campeggio,sos,walkie talkie,blackout",
    promo="Niente campo? Nessun problema. Scrivi agli amici vicini via Bluetooth e gli altri telefoni con l'app inoltrano il messaggio. Senza internet né account.",
    desc="""Niente campo? I tuoi amici ricevono comunque il tuo messaggio.

Ai festival, in montagna, su una nave o durante un blackout la rete mobile spesso non funziona. Nearsend tiene in contatto il tuo gruppo.

COME FUNZIONA
Nearsend invia i messaggi direttamente da telefono a telefono via Bluetooth. Non servono internet, SIM, account o numero di telefono.

MESSAGGI CHE ARRIVANO PIÙ LONTANO
Se il tuo amico è fuori portata, gli altri telefoni con Nearsend inoltrano il messaggio, fino a 5 telefoni di distanza. Se nessuno riesce ancora a raggiungerlo, i telefoni vicini lo conservano fino a 24 ore e lo consegnano quando si avvicinano.

CHAT PRIVATE
I messaggi privati sono crittografati end to end, quindi i telefoni che li inoltrano non possono leggerli. Vedi quando un messaggio è stato consegnato.

CHAT DI GRUPPO
Crea un gruppo per la tua compagnia. Ogni messaggio viene crittografato separatamente per ogni membro.

ALTRO CHE PUOI FARE
• Invia foto, messaggi vocali e piccoli file, come un biglietto
• Vedi chi è vicino sul radar e aggiungi amici con un codice QR
• Scrivi nel canale pubblico vicino (non crittografato, chiunque vicino può leggerlo)
• Invia un SOS a tutti i telefoni vicini, con la tua posizione se vuoi
• Blocca l'app con Face ID
• Usala in 12 lingue

PENSATA PER
Festival e concerti, trekking e campeggio, crociere e voli, luoghi isolati, blackout e guasti di rete.

BUONO A SAPERSI
• Entrambi i telefoni devono avere il Bluetooth attivo e Nearsend aperta o in background. Se chiudi l'app con uno scorrimento, i messaggi aspettano finché non la riapri.
• Ogni telefono arriva a circa 10-50 metri. Ogni telefono in più con Nearsend aiuta.
• L'SOS raggiunge solo i telefoni vicini con Nearsend. Non chiama i soccorsi. In caso di emergenza, chiama il 112.

PRIVACY
Niente pubblicità, account, tracciamento o server. Le tue chat restano sul tuo telefono. Nearsend non ha ancora avuto un audit di sicurezza indipendente.

Installala prima che ti serva e chiedi ai tuoi amici di fare lo stesso.""")

M["ar-SA"] = dict(
    name="Nearsend: دردشة بلا إنترنت",
    subtitle="رسائل عبر البلوتوث بلا شبكة",
    keywords="اوفلاين,ميش,قريب,وضع الطيران,مهرجان,تخييم,طوارئ,مشفر",
    promo="لا توجد تغطية؟ لا مشكلة. راسل أصدقاءك القريبين عبر البلوتوث، وتنقل الهواتف الأخرى التي عليها التطبيق رسالتك. بلا إنترنت وبلا حساب.",
    desc="""لا توجد تغطية؟ يمكن لأصدقائك استلام رسالتك رغم ذلك.

في المهرجانات وفي الجبال وعلى متن سفينة أو أثناء انقطاع الكهرباء، كثيرًا ما تتوقف شبكة الجوال. يُبقي Nearsend مجموعتك على تواصل.

كيف يعمل
يرسل Nearsend الرسائل مباشرة من هاتف إلى هاتف عبر البلوتوث. لا تحتاج إلى إنترنت أو شريحة SIM أو حساب أو رقم هاتف.

رسائل تصل أبعد
إذا كان صديقك خارج النطاق، تنقل الهواتف الأخرى التي عليها Nearsend الرسالة حتى 5 هواتف. وإذا لم يصل إليه أحد بعد، تحتفظ بها الهواتف القريبة حتى 24 ساعة وتسلّمها عندما تقترب منه.

محادثات خاصة
الرسائل الخاصة مشفّرة بين الطرفين، فلا تستطيع الهواتف التي تنقلها قراءتها. وترى متى سُلّمت الرسالة.

محادثات جماعية
أنشئ مجموعة لأصحابك. تُشفَّر كل رسالة بشكل منفصل لكل عضو.

ميزات أخرى
• أرسل صورًا ورسائل صوتية وملفات صغيرة مثل تذكرة
• اعرف من بالقرب على الرادار وأضف أصدقاء برمز QR
• اكتب في القناة العامة القريبة (غير مشفّرة، يقرؤها كل من بالقرب)
• أرسل نداء SOS إلى كل الهواتف القريبة، مع موقعك إن أردت
• اقفل التطبيق باستخدام Face ID
• استخدمه بـ 12 لغة

مصمم لـ
المهرجانات والحفلات، المشي والتخييم، الرحلات البحرية والجوية، الأماكن النائية، انقطاع الكهرباء والشبكة.

من المفيد أن تعرف
• يحتاج الهاتفان إلى تشغيل البلوتوث وإبقاء Nearsend مفتوحًا أو في الخلفية. إذا أغلقت التطبيق بالسحب، تنتظر الرسائل حتى تفتحه مجددًا.
• يصل كل هاتف إلى نحو 10 إلى 50 مترًا. وكل هاتف إضافي عليه Nearsend يساعد.
• يصل نداء SOS فقط إلى الهواتف القريبة التي عليها Nearsend. ولا يتصل بخدمات الطوارئ. في حالة الطوارئ، اتصل برقم الطوارئ المحلي.

الخصوصية
لا إعلانات ولا حسابات ولا تتبّع ولا خوادم. تبقى محادثاتك على هاتفك. لم يخضع Nearsend بعد لتدقيق أمني مستقل.

ثبّته قبل أن تحتاج إليه، واطلب من أصدقائك فعل الشيء نفسه.""")

M["tr"] = dict(
    name="Nearsend: İnternetsiz Sohbet",
    subtitle="Bluetooth ile mesajlaşma",
    keywords="offline,mesh,yakın,uçak modu,festival,kamp,yürüyüş,sos,telsiz,elektrik kesintisi,şifreli",
    promo="Çekmiyor mu? Sorun değil. Yakındaki arkadaşlarına Bluetooth ile yaz, uygulamanın olduğu diğer telefonlar mesajı iletsin. İnternet ve hesap gerekmez.",
    desc="""Telefon çekmiyor mu? Arkadaşların mesajını yine de alabilir.

Festivallerde, dağda, gemide ya da elektrik kesintisinde mobil şebeke çoğu zaman çöker. Nearsend grubunu bir arada tutar.

NASIL ÇALIŞIR
Nearsend mesajları Bluetooth ile doğrudan telefondan telefona gönderir. İnternet, SIM kart, hesap ya da telefon numarası gerekmez.

MESAJLAR DAHA UZAĞA GİDER
Arkadaşın menzil dışındaysa Nearsend olan diğer telefonlar mesajı iletir, 5 telefona kadar. Henüz kimse ulaşamıyorsa yakındaki telefonlar mesajı 24 saate kadar saklar ve yaklaştıklarında teslim eder.

ÖZEL SOHBETLER
Özel mesajlar uçtan uca şifrelidir, mesajı ileten telefonlar onu okuyamaz. Bir mesajın ne zaman teslim edildiğini görürsün.

GRUP SOHBETLERİ
Ekibin için bir grup oluştur. Her mesaj her üye için ayrı ayrı şifrelenir.

DAHA FAZLASI
• Fotoğraf, sesli mesaj ve bilet gibi küçük dosyalar gönder
• Radarda kimin yakında olduğunu gör, QR kod ile arkadaş ekle
• Herkese açık yakın kanalda yaz (şifresiz, yakındaki herkes okuyabilir)
• İstersen konumunla birlikte yakındaki tüm telefonlara SOS gönder
• Uygulamayı Face ID ile kilitle
• 12 dilde kullan

ŞUNLAR İÇİN
Festivaller ve konserler, yürüyüş ve kamp, gemi ve uçak yolculukları, uzak yerler, elektrik ve şebeke kesintileri.

BİLMENDE FAYDA VAR
• İki telefonda da Bluetooth açık, Nearsend açık ya da arka planda olmalı. Uygulamayı kaydırıp kapatırsan mesajlar sen yeniden açana kadar bekler.
• Her telefon yaklaşık 10 ila 50 metreye ulaşır. Nearsend olan her ek telefon yardımcı olur.
• SOS yalnızca yakındaki Nearsend olan telefonlara ulaşır. Acil servisi aramaz. Acil durumda 112'yi ara.

GİZLİLİK
Reklam yok, hesap yok, takip yok, sunucu yok. Sohbetlerin telefonunda kalır. Nearsend henüz bağımsız bir güvenlik denetiminden geçmedi.

İhtiyacın olmadan önce yükle, arkadaşlarından da aynısını yapmalarını iste.""")

M["ru"] = dict(
    name="Nearsend: чат без интернета",
    subtitle="Сообщения через Bluetooth",
    keywords="офлайн,меш,рядом,авиарежим,фестиваль,поход,sos,рация",
    promo="Нет связи? Не беда. Пишите друзьям рядом по Bluetooth, а другие телефоны с приложением передадут сообщение дальше. Без интернета и аккаунта.",
    desc="""Нет связи? Друзья всё равно получат ваше сообщение.

На фестивалях, в горах, на корабле или при отключении электричества мобильная сеть часто пропадает. Nearsend помогает вашей компании оставаться на связи.

КАК ЭТО РАБОТАЕТ
Nearsend передаёт сообщения напрямую с телефона на телефон по Bluetooth. Не нужны интернет, SIM-карта, аккаунт или номер телефона.

СООБЩЕНИЯ ИДУТ ДАЛЬШЕ
Если друг вне зоны действия, другие телефоны с Nearsend передадут сообщение дальше, до 5 телефонов. Если пока никто не может до него дотянуться, телефоны рядом хранят сообщение до 24 часов и доставят его, когда окажутся рядом.

ЛИЧНЫЕ ЧАТЫ
Личные сообщения защищены сквозным шифрованием, поэтому телефоны, которые их передают, не могут их прочитать. Вы видите, когда сообщение доставлено.

ГРУППОВЫЕ ЧАТЫ
Создайте группу для своей компании. Каждое сообщение шифруется отдельно для каждого участника.

ЧТО ЕЩЁ МОЖНО
• Отправлять фото, голосовые сообщения и небольшие файлы, например билет
• Видеть на радаре, кто рядом, и добавлять друзей по QR-коду
• Писать в открытый канал рядом (без шифрования, его читают все поблизости)
• Отправить SOS всем телефонам рядом, по желанию с вашим местоположением
• Защитить приложение Face ID
• Пользоваться им на 12 языках

ДЛЯ ЧЕГО
Фестивали и концерты, походы и кемпинг, круизы и перелёты, отдалённые места, отключения электричества и связи.

ПОЛЕЗНО ЗНАТЬ
• На обоих телефонах должен быть включён Bluetooth, а Nearsend открыт или работать в фоне. Если смахнуть приложение, сообщения подождут, пока вы снова его не откроете.
• Каждый телефон достаёт примерно на 10–50 метров. Каждый дополнительный телефон с Nearsend помогает.
• SOS доходит только до телефонов с Nearsend поблизости. Он не вызывает экстренные службы. В экстренной ситуации звоните 112.

КОНФИДЕНЦИАЛЬНОСТЬ
Без рекламы, аккаунтов, слежки и серверов. Ваши чаты остаются на телефоне. Nearsend пока не проходил независимый аудит безопасности.

Установите его заранее и попросите друзей сделать то же самое.""")

M["zh-Hans"] = dict(
    name="Nearsend：无网络聊天",
    subtitle="蓝牙传消息，没信号也能聊",
    keywords="离线,网状,附近,飞行模式,音乐节,徒步,露营,对讲机,停电,加密",
    promo="没有信号？没关系。通过蓝牙给附近的朋友发消息，装了应用的其他手机会帮你转发。无需网络，无需账号。",
    desc="""没有信号？朋友依然能收到你的消息。

在音乐节、山里、船上或停电时，手机网络经常失灵。Nearsend 让你的小伙伴保持联系。

工作原理
Nearsend 通过蓝牙在手机之间直接发送消息。无需网络、SIM 卡、账号或手机号。

消息传得更远
如果朋友不在范围内，装有 Nearsend 的其他手机会帮你转发，最多经过 5 部手机。如果暂时没人能联系到对方，附近的手机会保存消息最多 24 小时，等靠近时再送达。

私密聊天
私信采用端到端加密，转发的手机无法读取。你能看到消息何时已送达。

群聊
为你的小伙伴建一个群。每条消息都会为每位成员单独加密。

更多功能
• 发送照片、语音消息和门票等小文件
• 在雷达上查看附近的人，扫二维码添加好友
• 在附近公开频道发言（不加密，附近的人都能看到）
• 向附近所有手机发送 SOS，可选附带你的位置
• 用面容 ID 锁定应用
• 支持 12 种语言

适用场景
音乐节和演唱会、徒步和露营、邮轮和航班、偏远地区、停电和断网。

须知
• 双方手机都需要打开蓝牙，并让 Nearsend 保持打开或在后台运行。如果上滑关闭应用，消息会等到你再次打开时才收到。
• 每部手机的覆盖范围约 10 到 50 米。多一部装有 Nearsend 的手机就多一份帮助。
• SOS 只能送达附近装有 Nearsend 的手机，不会拨打急救电话。遇到紧急情况，请拨打当地急救号码。

隐私
没有广告、没有账号、没有追踪、没有服务器。聊天记录只保存在你的手机上。Nearsend 尚未经过独立的安全审计。

在需要之前先装好，也请朋友们一起装上。""")

M["ja"] = dict(
    name="Nearsend：圏外でもチャット",
    subtitle="Bluetoothでメッセージ",
    keywords="オフライン,メッシュ,近く,機内モード,フェス,登山,キャンプ,停電,暗号化",
    promo="圏外でも大丈夫。Bluetoothで近くの友だちにメッセージを送れて、アプリを入れたほかのスマホが転送します。ネットもアカウントも不要です。",
    desc="""圏外でも、友だちにメッセージが届きます。

フェスや山の中、船の上、停電のときには、携帯の電波がつながらないことがよくあります。Nearsend ならグループで連絡を取り合えます。

しくみ
Nearsend は Bluetooth でスマホからスマホへ直接メッセージを送ります。インターネット、SIM カード、アカウント、電話番号は必要ありません。

メッセージはもっと遠くへ
友だちが範囲外にいるときは、Nearsend を入れたほかのスマホが最大 5 台先までメッセージを転送します。まだ誰も届けられないときは、近くのスマホが最大 24 時間保管し、近づいたときに届けます。

プライベートチャット
個別メッセージはエンドツーエンドで暗号化されるので、転送するスマホは内容を読めません。メッセージが届いたかどうかも分かります。

グループチャット
仲間のグループを作れます。メッセージはメンバーごとに個別に暗号化されます。

ほかにできること
• 写真、ボイスメッセージ、チケットなどの小さなファイルを送る
• レーダーで近くの人を確認し、QR コードで友だちを追加する
• 近くの公開チャンネルに投稿する（暗号化なし、近くの人は誰でも読めます）
• 近くのすべてのスマホに SOS を送る（位置情報の追加も可能）
• Face ID でアプリをロックする
• 12 か国語で使える

こんなときに
フェスやライブ、登山やキャンプ、クルーズや飛行機、人里離れた場所、停電や通信障害。

知っておきたいこと
• 両方のスマホで Bluetooth をオンにし、Nearsend を開いたままかバックグラウンドにしておいてください。アプリをスワイプで終了すると、次に開くまでメッセージは届きません。
• 1 台あたり約 10〜50 メートル届きます。Nearsend を入れたスマホが増えるほど届きやすくなります。
• SOS は Nearsend を入れた近くのスマホにしか届かず、緊急通報はしません。緊急時は 110 番や 119 番に電話してください。

プライバシー
広告なし、アカウントなし、トラッキングなし、サーバーなし。チャットはあなたのスマホにだけ保存されます。Nearsend はまだ第三者によるセキュリティ監査を受けていません。

必要になる前に入れておき、友だちにも入れてもらいましょう。""")

# What's New for 1.0.2.
WN = {
"en-US": """• Long-press a picture in a chat to Reply, Reply privately, Forward, Copy or Save it to Photos
• Reply privately: answer one person from a group or the Nearby channel in your private chat with them
• New switch in You › Notifications to show or hide the Nearby channel
• More private: your private messages no longer carry your name, and new installs show you to strangers as "Nearsend user" (change it in You › Privacy)
• Nobody around yet? A new card helps you invite your crew with a QR code or a link
• Not finding anyone? A new connection check shows what is working and what to try
• If you swipe the app away, it tells you that messages will wait until you open it again
• Message info now explains the difference between Sent and Delivered
• Pages fit better at the largest text sizes
• Small fixes and improvements""",
"sv": """• Tryck länge på en bild i en chatt för att Svara, Svara privat, Vidarebefordra, Kopiera eller Spara den i Bilder
• Svara privat: svara en person från en grupp eller Kanal i närheten i er privata chatt
• Ny knapp under Du › Notiser för att visa eller dölja Kanal i närheten
• Mer privat: dina privata meddelanden innehåller inte längre ditt namn, och nya installationer visar dig som "Nearsend user" för främlingar (ändra under Du › Integritet)
• Ingen i närheten än? Ett nytt kort hjälper dig att bjuda in gänget med en QR-kod eller en länk
• Hittar du ingen? En ny anslutningskontroll visar vad som fungerar och vad du kan prova
• Om du sveper bort appen berättar den att meddelandena väntar tills du öppnar den igen
• Meddelandeinfo förklarar nu skillnaden mellan Skickat och Levererat
• Sidorna passar bättre med den största textstorleken
• Små rättningar och förbättringar""",
"es-ES": """• Mantén pulsada una imagen en un chat para Responder, Responder en privado, Reenviar, Copiar o Guardar en Fotos
• Responder en privado: contesta a una persona de un grupo o del Canal cercano en vuestro chat privado
• Nuevo interruptor en Tú › Notificaciones para mostrar u ocultar el Canal cercano
• Más privado: tus mensajes privados ya no llevan tu nombre, y en instalaciones nuevas los desconocidos te ven como "Nearsend user" (cámbialo en Tú › Privacidad)
• ¿Aún no hay nadie cerca? Una nueva tarjeta te ayuda a invitar a tu grupo con un código QR o un enlace
• ¿No encuentras a nadie? Una nueva comprobación de conexión muestra qué funciona y qué probar
• Si cierras la app deslizando, te avisa de que los mensajes esperarán hasta que la vuelvas a abrir
• La información del mensaje explica ahora la diferencia entre Enviado y Entregado
• Las pantallas se ven mejor con el tamaño de texto más grande
• Pequeñas correcciones y mejoras""",
"fr-FR": """• Appui long sur une image dans une discussion pour Répondre, Répondre en privé, Transférer, Copier ou l'Enregistrer dans Photos
• Répondre en privé : répondez à une personne d'un groupe ou du Canal de proximité dans votre discussion privée
• Nouvel interrupteur dans Moi › Notifications pour afficher ou masquer le Canal de proximité
• Plus privé : vos messages privés ne contiennent plus votre nom, et les nouvelles installations vous montrent aux inconnus comme « Nearsend user » (modifiable dans Moi › Confidentialité)
• Personne autour pour l'instant ? Une nouvelle carte vous aide à inviter votre bande avec un code QR ou un lien
• Vous ne trouvez personne ? Une nouvelle vérification de connexion montre ce qui marche et quoi essayer
• Si vous fermez l'app d'un geste, elle vous prévient que les messages attendront sa réouverture
• Les infos du message expliquent maintenant la différence entre Envoyé et Remis
• Les écrans s'adaptent mieux aux plus grandes tailles de texte
• Petites corrections et améliorations""",
"de-DE": """• Halte ein Bild im Chat gedrückt, um zu Antworten, Privat zu antworten, Weiterzuleiten, zu Kopieren oder es in Fotos zu Sichern
• Privat antworten: Antworte einer Person aus einer Gruppe oder dem Kanal in der Nähe in eurem privaten Chat
• Neuer Schalter unter Du › Mitteilungen, um den Kanal in der Nähe ein- oder auszublenden
• Mehr Privatsphäre: Deine privaten Nachrichten enthalten deinen Namen nicht mehr, und bei neuen Installationen sehen Fremde dich als „Nearsend user“ (änderbar unter Du › Privatsphäre)
• Noch niemand da? Eine neue Karte hilft dir, deine Crew per QR-Code oder Link einzuladen
• Niemand gefunden? Eine neue Verbindungsprüfung zeigt, was funktioniert und was du probieren kannst
• Wischst du die App weg, sagt sie dir, dass Nachrichten warten, bis du sie wieder öffnest
• Die Nachrichteninfo erklärt jetzt den Unterschied zwischen Gesendet und Zugestellt
• Seiten passen besser bei den größten Textgrößen
• Kleine Fehlerbehebungen und Verbesserungen""",
"pt-PT": """• Mantenha premida uma imagem numa conversa para Responder, Responder em privado, Reencaminhar, Copiar ou Guardar em Fotografias
• Responder em privado: responda a uma pessoa de um grupo ou do Canal próximo na vossa conversa privada
• Novo interruptor em Você › Notificações para mostrar ou ocultar o Canal próximo
• Mais privado: as suas mensagens privadas já não levam o seu nome, e nas novas instalações os desconhecidos veem-no como "Nearsend user" (altere em Você › Privacidade)
• Ainda ninguém por perto? Um novo cartão ajuda-o a convidar o seu grupo com um código QR ou uma ligação
• Não encontra ninguém? Uma nova verificação da ligação mostra o que funciona e o que experimentar
• Se fechar a app deslizando, ela avisa que as mensagens esperam até a voltar a abrir
• As informações da mensagem explicam agora a diferença entre Enviado e Entregue
• As páginas adaptam-se melhor aos maiores tamanhos de texto
• Pequenas correções e melhorias""",
"it": """• Tieni premuta un'immagine in una chat per Rispondere, Rispondere in privato, Inoltrarla, Copiarla o Salvarla in Foto
• Rispondi in privato: rispondi a una persona di un gruppo o del Canale vicino nella vostra chat privata
• Nuovo interruttore in Tu › Notifiche per mostrare o nascondere il Canale vicino
• Più privacy: i tuoi messaggi privati non contengono più il tuo nome e nelle nuove installazioni gli sconosciuti ti vedono come "Nearsend user" (modificabile in Tu › Privacy)
• Ancora nessuno intorno? Una nuova scheda ti aiuta a invitare il tuo gruppo con un codice QR o un link
• Non trovi nessuno? Un nuovo controllo della connessione mostra cosa funziona e cosa provare
• Se chiudi l'app con uno scorrimento, ti avvisa che i messaggi aspetteranno finché non la riapri
• Le info del messaggio spiegano ora la differenza tra Inviato e Consegnato
• Le schermate si adattano meglio alle dimensioni del testo più grandi
• Piccole correzioni e miglioramenti""",
"ar-SA": """• اضغط مطوّلًا على صورة في المحادثة للرد أو الرد بشكل خاص أو إعادة التوجيه أو النسخ أو حفظها في الصور
• الرد بشكل خاص: أجب شخصًا من مجموعة أو من قناة القريبين في محادثتكما الخاصة
• مفتاح جديد في أنت › الإشعارات لإظهار قناة القريبين أو إخفائها
• خصوصية أكبر: لم تعد رسائلك الخاصة تحمل اسمك، وفي التثبيتات الجديدة يراك الغرباء باسم "Nearsend user" (غيّر ذلك من أنت › الخصوصية)
• لا أحد بالقرب بعد؟ بطاقة جديدة تساعدك على دعوة مجموعتك برمز QR أو برابط
• لا تجد أحدًا؟ فحص اتصال جديد يوضح ما يعمل وما يمكنك تجربته
• إذا أغلقت التطبيق بالسحب، يخبرك أن الرسائل ستنتظر حتى تفتحه مجددًا
• توضّح معلومات الرسالة الآن الفرق بين «تم الإرسال» و«تم التسليم»
• تتلاءم الصفحات أفضل مع أكبر أحجام النص
• إصلاحات وتحسينات صغيرة""",
"tr": """• Bir sohbette resme uzun bas: Yanıtla, Özelden yanıtla, İlet, Kopyala ya da Fotoğraflar'a Kaydet
• Özelden yanıtla: bir gruptan ya da Yakındaki kanaldan birine özel sohbetinizde yanıt ver
• Yakındaki kanalı göstermek ya da gizlemek için Sen › Bildirimler'de yeni bir anahtar
• Daha gizli: özel mesajların artık adını taşımıyor ve yeni kurulumlarda yabancılar seni "Nearsend user" olarak görüyor (Sen › Gizlilik'ten değiştir)
• Henüz kimse yok mu? Yeni bir kart, ekibini QR kod ya da bağlantıyla davet etmene yardım ediyor
• Kimseyi bulamıyor musun? Yeni bağlantı kontrolü neyin çalıştığını ve neyi deneyebileceğini gösteriyor
• Uygulamayı kaydırıp kapatırsan, mesajların sen yeniden açana kadar bekleyeceğini söylüyor
• Mesaj bilgisi artık Gönderildi ile Teslim edildi arasındaki farkı açıklıyor
• Sayfalar en büyük yazı boyutlarına daha iyi uyuyor
• Küçük düzeltmeler ve iyileştirmeler""",
"ru": """• Долгое нажатие на фото в чате: Ответить, Ответить лично, Переслать, Копировать или Сохранить в Фото
• Ответить лично: ответьте человеку из группы или Канала рядом в вашем личном чате
• Новый переключатель в Профиль › Уведомления, чтобы показать или скрыть Канал рядом
• Больше приватности: личные сообщения больше не содержат вашего имени, а после новой установки незнакомые видят вас как «Nearsend user» (меняется в Профиль › Конфиденциальность)
• Рядом пока никого? Новая карточка поможет пригласить своих по QR-коду или ссылке
• Никого не видно? Новая проверка соединения показывает, что работает и что попробовать
• Если смахнуть приложение, оно предупредит, что сообщения подождут, пока вы его не откроете
• В сведениях о сообщении теперь объяснена разница между «Отправлено» и «Доставлено»
• Экраны лучше выглядят при самом крупном тексте
• Небольшие исправления и улучшения""",
"zh-Hans": """• 在聊天中长按图片，可以回复、私下回复、转发、复制或保存到照片
• 私下回复：在你们的私聊中回复群组或附近频道里的某个人
• 在“我的 › 通知”中新增开关，可显示或隐藏附近频道
• 更加私密：私信不再附带你的名字，新安装时陌生人看到的是“Nearsend user”（可在“我的 › 隐私”中更改）
• 附近还没有人？新的卡片帮你用二维码或链接邀请伙伴
• 找不到任何人？新的连接检查会显示哪些正常、可以试试什么
• 如果上滑关闭应用，它会提醒你消息会等到你再次打开时才收到
• 消息信息现在会说明“已发送”和“已送达”的区别
• 在最大字号下页面显示更好
• 小修复和改进""",
"ja": """• チャットの写真を長押しして、返信、個別に返信、転送、コピー、写真に保存ができます
• 個別に返信：グループや近くのチャンネルの相手に、2人のチャットで返信できます
• 自分 › 通知 に、近くのチャンネルを表示・非表示にするスイッチを追加
• よりプライベートに：個別メッセージに名前が含まれなくなり、新しくインストールすると知らない人には「Nearsend user」と表示されます（自分 › プライバシーで変更可能）
• まだ誰もいない？新しいカードから QR コードやリンクで仲間を招待できます
• 誰も見つからない？新しい接続チェックで、動いているものと試すことを確認できます
• アプリをスワイプで終了すると、次に開くまでメッセージは届かないことをお知らせします
• メッセージ情報で「送信済み」と「配信済み」の違いを説明するようになりました
• 最大の文字サイズでも画面が見やすくなりました
• 細かな修正と改善""",
}


STOP = {"no", "with", "the", "a", "and", "of", "per", "via", "sin", "sans", "sem", "senza", "ohne", "utan", "ile", "без",
        "through", "через"}


# What's New in 1.0.3 (compass, longer messages, faster photos, iPad layout).
WN103 = {
"en-US": """• Live location: share where you are with one friend for 15 minutes to 1 hour, and they follow a compass arrow to you. Encrypted, and it stops by itself
• Longer messages: up to 2,000 characters in private chats and groups
• Photos and voice messages are sent faster between phones with this version
• On iPad, your chat list stays beside the open chat, and Nearby shows the radar beside the people
• Small fixes and improvements""",
"sv": """• Liveplats: dela var du är med en vän i 15 minuter till 1 timme, så följer de en kompasspil till dig. Krypterad, och den slutar av sig själv
• Längre meddelanden: upp till 2 000 tecken i privata chattar och grupper
• Bilder och röstmeddelanden skickas snabbare mellan telefoner med den här versionen
• På iPad ligger chattlistan bredvid den öppna chatten, och I närheten visar radarn bredvid personerna
• Små rättningar och förbättringar""",
"es-ES": """• Ubicación en directo: comparte dónde estás con un amigo de 15 minutos a 1 hora, y te encontrará siguiendo una flecha de brújula. Cifrada, y se detiene sola
• Mensajes más largos: hasta 2000 caracteres en chats privados y grupos
• Las fotos y los mensajes de voz se envían más rápido entre teléfonos con esta versión
• En el iPad, la lista de chats queda al lado del chat abierto, y Cerca muestra el radar junto a las personas
• Pequeñas correcciones y mejoras""",
"fr-FR": """• Position en direct : partagez où vous êtes avec un ami de 15 minutes à 1 heure, il vous rejoint en suivant une flèche de boussole. Chiffrée, et elle s'arrête toute seule
• Messages plus longs : jusqu'à 2 000 caractères dans les discussions privées et les groupes
• Les photos et les messages vocaux partent plus vite entre téléphones avec cette version
• Sur iPad, la liste des discussions reste à côté de la discussion ouverte, et À proximité affiche le radar à côté des personnes
• Petites corrections et améliorations""",
"de-DE": """• Live-Standort: Teile 15 Minuten bis 1 Stunde lang mit einem Freund, wo du bist, und er folgt einem Kompasspfeil zu dir. Verschlüsselt, und er endet von selbst
• Längere Nachrichten: bis zu 2.000 Zeichen in privaten Chats und Gruppen
• Fotos und Sprachnachrichten werden mit dieser Version schneller zwischen Telefonen gesendet
• Auf dem iPad bleibt die Chatliste neben dem offenen Chat, und In der Nähe zeigt das Radar neben den Personen
• Kleine Korrekturen und Verbesserungen""",
"pt-PT": """• Localização em direto: partilhe onde está com um amigo durante 15 minutos a 1 hora, e ele segue uma seta de bússola até si. Encriptada, e para sozinha
• Mensagens mais longas: até 2000 caracteres em conversas privadas e grupos
• Fotos e mensagens de voz são enviadas mais depressa entre telefones com esta versão
• No iPad, a lista de conversas fica ao lado da conversa aberta, e Por perto mostra o radar ao lado das pessoas
• Pequenas correções e melhorias""",
"it": """• Posizione in tempo reale: condividi dove sei con un amico da 15 minuti a 1 ora, e lui ti raggiunge seguendo una freccia della bussola. Crittografata, e si ferma da sola
• Messaggi più lunghi: fino a 2.000 caratteri nelle chat private e nei gruppi
• Foto e messaggi vocali vengono inviati più velocemente tra telefoni con questa versione
• Su iPad l'elenco delle chat resta accanto alla chat aperta, e Vicino mostra il radar accanto alle persone
• Piccole correzioni e miglioramenti""",
"ar-SA": """• الموقع المباشر: شارك مكانك مع صديق واحد من 15 دقيقة إلى ساعة، ليصل إليك باتباع سهم البوصلة. مشفّر، ويتوقف تلقائيًا
• رسائل أطول: حتى 2000 حرف في المحادثات الخاصة والمجموعات
• تُرسل الصور والرسائل الصوتية أسرع بين الهواتف بهذا الإصدار
• على iPad تبقى قائمة المحادثات بجانب المحادثة المفتوحة، ويعرض «بالقرب مني» الرادار بجانب الأشخاص
• إصلاحات وتحسينات صغيرة""",
"tr": """• Canlı konum: Bulunduğun yeri 15 dakikadan 1 saate kadar bir arkadaşınla paylaş, o da pusula okunu izleyerek sana gelsin. Şifreli ve kendiliğinden durur
• Daha uzun mesajlar: Özel sohbetlerde ve gruplarda 2.000 karaktere kadar
• Bu sürümle fotoğraflar ve sesli mesajlar telefonlar arasında daha hızlı gönderilir
• iPad'de sohbet listesi açık sohbetin yanında kalır, Yakınlar da radarı kişilerin yanında gösterir
• Küçük düzeltmeler ve iyileştirmeler""",
"ru": """• Геопозиция в реальном времени: поделитесь местом с другом на время от 15 минут до 1 часа, и он найдёт вас по стрелке компаса. Зашифровано и выключается само
• Длинные сообщения: до 2000 символов в личных чатах и группах
• Фото и голосовые сообщения передаются между телефонами быстрее с этой версией
• На iPad список чатов остаётся рядом с открытым чатом, а «Рядом» показывает радар рядом со списком людей
• Небольшие исправления и улучшения""",
"zh-Hans": """• 实时位置：与一位朋友共享你的位置 15 分钟到 1 小时，对方跟着指南针箭头就能找到你。全程加密，到时自动停止
• 更长的消息：私聊和群组中最多 2000 个字符
• 使用此版本的手机之间，照片和语音消息发送得更快
• 在 iPad 上，聊天列表会留在打开的聊天旁边，“附近”页面的雷达与人员列表并排显示
• 小修复和改进""",
"ja": """• リアルタイムの位置：15分から1時間、1人の友達と居場所を共有すると、相手はコンパスの矢印をたどってあなたを見つけられます。暗号化され、時間になると自動で止まります
• 長いメッセージ：個別チャットとグループで最大2,000文字
• このバージョン同士なら、写真とボイスメッセージがより速く届きます
• iPadではチャットリストが開いているチャットの横に表示され、「近く」ではレーダーと人のリストが並びます
• 細かな修正と改善""",
}


def words(t):
    return {w for w in re.findall(r"\w+", t.lower()) if w not in STOP and len(w) > 2}


def check(loc, m):
    errs = []
    if len(m["name"]) > 30: errs.append(f"name {len(m['name'])} > 30")
    if len(m["subtitle"]) > 30: errs.append(f"subtitle {len(m['subtitle'])} > 30")
    kb = len(m["keywords"].encode())
    if kb > 100: errs.append(f"keywords {kb} bytes > 100")
    toks = m["keywords"].split(",")
    bad = [t for t in toks if not t or t != t.strip() or len(t) <= 2 and not t.isascii() is False and len(t) <= 2]
    bad = [t for t in toks if not t or t != t.strip() or (t.isascii() and len(t) <= 2)]
    if bad: errs.append(f"bad keyword tokens {bad}")
    if len(m["promo"]) > 170: errs.append(f"promo {len(m['promo'])} > 170")
    if len(m["desc"]) > 4000: errs.append(f"description {len(m['desc'])} > 4000")
    if len(WN.get(loc, "")) == 0 or len(WN[loc]) > 4000: errs.append("What's New missing or over 4000")
    rep = (words(m["name"]) | words(m["subtitle"])) & set().union(*[words(t) for t in toks])
    rep -= {"nearsend"}
    if rep: errs.append(f"keyword repeats name or subtitle: {sorted(rep)}")
    for field in ("name", "subtitle", "promo", "desc"):
        if re.search(r"\s[–—-]\s|—", m[field]): errs.append(f"dash used as punctuation in {field}")
    return errs, kb


def main():
    out = os.path.join(os.path.dirname(__file__), "..", "docs", "nearsend-chat", "metadata")
    os.makedirs(out, exist_ok=True)
    failed = False
    for loc, m in M.items():
        errs, kb = check(loc, m)
        print(f"{loc:8} name {len(m['name']):2}/30  subtitle {len(m['subtitle']):2}/30  keywords {kb:3}/100 B  "
              f"promo {len(m['promo']):3}/170  desc {len(m['desc']):4}/4000  {'OK' if not errs else 'ERR ' + '; '.join(errs)}")
        failed |= bool(errs)
        with open(os.path.join(out, f"{loc}.md"), "w", encoding="utf-8") as f:
            f.write(f"# App Store text: {loc}\n\nGenerated by `scripts/store_metadata.py`; edit the script, not this file.\n\n")
            f.write(f"| Field | Text | Length |\n|---|---|---|\n")
            f.write(f"| Name | {m['name']} | {len(m['name'])}/30 |\n| Subtitle | {m['subtitle']} | {len(m['subtitle'])}/30 |\n")
            f.write(f"| Keywords | `{m['keywords']}` | {kb}/100 bytes |\n| Promotional text | {m['promo']} | {len(m['promo'])}/170 |\n\n")
            f.write(f"## Description ({len(m['desc'])}/4000)\n\n```\n{m['desc']}\n```\n")
            f.write(f"\n## What's New in 1.0.2 ({len(WN[loc])}/4000)\n\n```\n{WN[loc]}\n```\n")
            f.write(f"\n## What's New in 1.0.3 ({len(WN103[loc])}/4000)\n\n```\n{WN103[loc]}\n```\n")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
