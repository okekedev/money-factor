#!/usr/bin/env python3
"""Create/update App Store version localizations for 17 target locales
(en-US remains the primary, set by asc_set_metadata.py).

Each localization gets:
  - Subtitle (≤30 chars) translated
  - Promotional Text (≤170 chars) translated
  - Keywords (≤100 chars) translated for that market's search terms
  - Description translated

Name lives at the app-info level and is brand-consistent
("Money Factor: Lease & Loan") across locales — the term "money factor"
is jargon US dealers use, and we deliberately keep it in English for SEO
in every market.

Privacy / Support / Marketing URLs stay the same en-US URLs across
locales — those pages are English-only for now.
"""
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt

KEY_ID    = "V8FBWK55MT"
ISSUER_ID = "196f43aa-4520-4178-a7df-68db3cf7ee76"
P8_PATH   = Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{KEY_ID}.p8"
BUNDLE_ID = "com.christianokeke.LeaseAPR"
API       = "https://api.appstoreconnect.apple.com"

SUPPORT = "https://sundai.us/leaseapr/support/"
MARKETING = "https://sundai.us/leaseapr/"


# Per-locale translations. ASC uses BCP-47-ish codes ("es-MX", "pt-BR",
# "zh-Hans", etc.). For locales without a region (ja, ko, ru, it, nl) we use
# the bare code Apple expects.
L = {
    "es-MX": {
        "subtitle": "Tasa real para cualquier auto",
        "promo": "Ingresa los números de tu agencia. Ve la APR real, el factor de dinero y el costo real por kilómetro en segundos.",
        "keywords": "auto,factor,APR,tasa,arrendamiento,préstamo,calculadora,coche,carro,pago,mensual,leasing",
        "description": """Descifra el factor de dinero que tu agencia espera que ignores. Money Factor convierte los números de un arrendamiento o préstamo de auto en el único dato que importa: tu APR real.

Escribe el precio, el pago mensual, el residual y el plazo, y verás al instante la tasa de interés real, además del costo real por kilómetro durante el plazo del arrendamiento o préstamo.

QUÉ HACE
• Calcula la APR real de cualquier cotización de arrendamiento (factor de dinero descifrado automáticamente)
• Calcula la APR de préstamos para autos del mismo modo, incluso cuando la agencia infla la tasa
• Costo por kilómetro durante el plazo para comparar manzanas con manzanas
• Cambia entre Arrendamiento y Préstamo con un toque
• Guarda y compara ofertas de varias agencias
• Comparte un desglose limpio por mensaje, correo o AirDrop

GRATIS, PRO ES UN SOLO PAGO
La calculadora es gratis, sin anuncios y sin rastreo. Guarda hasta 3 ofertas gratis. Money Factor Pro desbloquea ofertas guardadas ilimitadas con un solo pago. Sin suscripciones.

PRIVACIDAD PRIMERO
Todos los cálculos ocurren en tu dispositivo. La app nunca sube tus datos, nunca te rastrea, nunca ve la información de tu agencia.

Política de privacidad: https://sundai.us/leaseapr/privacy/
Términos de uso: https://sundai.us/leaseapr/terms/""",
    },
    "es-ES": {
        "subtitle": "TAE real de cualquier trato",
        "promo": "Introduce los números de tu concesionario. Mira la TAE real, el factor de dinero y el coste real por kilómetro en segundos.",
        "keywords": "coche,leasing,renting,préstamo,TAE,calculadora,auto,factor,pago,mensual,financiación",
        "description": """Descifra el factor de dinero que tu concesionario espera que no veas. Money Factor convierte los números de un leasing o préstamo de coche en el único dato que importa: tu TAE real.

Escribe el precio, la cuota mensual, el valor residual y el plazo, y verás al instante el tipo de interés real, además del coste real por kilómetro durante todo el contrato.

QUÉ HACE
• Calcula la TAE real de cualquier oferta de leasing (factor de dinero traducido automáticamente)
• Calcula la TAE de préstamos para coche, incluso cuando el concesionario infla el tipo
• Coste por kilómetro durante el plazo para comparar igual con igual
• Cambia entre Leasing y Préstamo con un toque
• Guarda y compara ofertas de varios concesionarios
• Comparte un resumen limpio por SMS, correo o AirDrop

GRATIS, PRO ES UN SOLO PAGO
La calculadora es gratis, sin anuncios y sin seguimiento. Guarda hasta 3 ofertas gratis. Money Factor Pro desbloquea ofertas guardadas ilimitadas con un solo pago. Sin suscripciones.

Política de privacidad: https://sundai.us/leaseapr/privacy/
Condiciones de uso: https://sundai.us/leaseapr/terms/""",
    },
    "pt-BR": {
        "subtitle": "TAC real em qualquer carro",
        "promo": "Digite os números da concessionária. Veja a TAC real, o money factor e o custo real por quilômetro em segundos.",
        "keywords": "carro,leasing,financiamento,calculadora,TAC,juros,prestação,mensal,concessionária,automotivo",
        "description": """Desvende o money factor que a concessionária espera que você ignore. Money Factor transforma os números de um leasing ou financiamento em um único dado que importa: sua taxa real de juros.

Digite o preço, a parcela mensal, o residual e o prazo, e veja na hora a taxa real, além do custo real por quilômetro durante todo o contrato.

O QUE FAZ
• Calcula a taxa real de qualquer leasing (money factor decodificado automaticamente)
• Calcula a taxa de financiamento de carro, mesmo quando a concessionária infla a taxa
• Custo por quilômetro durante o prazo para comparar maçãs com maçãs
• Alterna entre Leasing e Financiamento com um toque
• Salva e compara ofertas de diferentes concessionárias
• Compartilha um resumo limpo por mensagem, e-mail ou AirDrop

GRÁTIS, O PRO É UMA COMPRA ÚNICA
A calculadora é grátis, sem anúncios e sem rastreio. Salve até 3 ofertas de graça. O Money Factor Pro libera ofertas salvas ilimitadas com uma única compra. Sem assinaturas.

Política de privacidade: https://sundai.us/leaseapr/privacy/
Termos de uso: https://sundai.us/leaseapr/terms/""",
    },
    "fr-FR": {
        "subtitle": "TAEG réel sur tout véhicule",
        "promo": "Saisis les chiffres du concessionnaire. Vois le TAEG réel, le money factor et le coût réel au kilomètre en quelques secondes.",
        "keywords": "voiture,leasing,LOA,LLD,prêt,calculatrice,TAEG,taux,mensualité,concessionnaire,auto",
        "description": """Décode le money factor que le concessionnaire espère que tu ignoreras. Money Factor transforme les chiffres d'un leasing ou d'un prêt auto en l'unique nombre qui compte : ton TAEG réel.

Saisis le prix, la mensualité, la valeur résiduelle et la durée, et tu verras instantanément le taux d'intérêt réel, plus le coût réel au kilomètre sur toute la durée du contrat.

CE QU'ELLE FAIT
• Calcule le TAEG réel à partir d'une offre de leasing (money factor décodé automatiquement)
• Calcule le TAEG d'un prêt auto, même quand le concessionnaire gonfle le taux
• Coût par kilomètre sur la durée pour comparer offres comparables
• Bascule entre Leasing et Prêt en un toucher
• Sauvegarde et compare les offres de plusieurs concessionnaires
• Partage un récapitulatif clair par SMS, e-mail ou AirDrop

GRATUITE, PRO EN UN SEUL ACHAT
La calculatrice est gratuite, sans pub ni pistage. Enregistre jusqu'à 3 offres gratuitement. Money Factor Pro débloque les offres enregistrées illimitées en un seul achat. Pas d'abonnement.

Politique de confidentialité : https://sundai.us/leaseapr/privacy/
Conditions d'utilisation : https://sundai.us/leaseapr/terms/""",
    },
    "fr-CA": {
        "subtitle": "TAP réel sur tout véhicule",
        "promo": "Tape les chiffres du concessionnaire. Vois le taux annuel réel, le money factor et le coût réel au kilomètre en quelques secondes.",
        "keywords": "auto,location,bail,prêt,calculatrice,taux,TAP,mensualité,concessionnaire,véhicule",
        "description": """Décode le money factor que le concessionnaire espère que tu ne verras pas. Money Factor transforme les chiffres d'une location à long terme ou d'un prêt auto en l'unique chiffre qui compte : ton taux annuel réel.

Entre le prix, la mensualité, la valeur résiduelle et la durée, et vois sur-le-champ le taux d'intérêt réel, plus le coût réel au kilomètre sur toute la durée du contrat.

CE QU'ELLE FAIT
• Calcule le taux réel d'une location (money factor décodé automatiquement)
• Calcule le taux d'un prêt auto, même quand le concessionnaire ajoute une marge
• Coût par kilomètre sur la durée pour comparer pomme avec pomme
• Bascule entre Location et Prêt en un toucher
• Sauvegarde et compare les offres de plusieurs concessionnaires
• Partage un résumé propre par texto, courriel ou AirDrop

GRATUITE, PRO EN UN SEUL ACHAT
La calculatrice est gratuite, sans pub ni suivi. Enregistre jusqu'à 3 offres gratuitement. Money Factor Pro débloque les offres enregistrées illimitées en un seul achat. Aucun abonnement.

Confidentialité : https://sundai.us/leaseapr/privacy/
Conditions : https://sundai.us/leaseapr/terms/""",
    },
    "de-DE": {
        "subtitle": "Echter Zins jedes Autodeals",
        "promo": "Tippe die Zahlen vom Händler ein. Sieh den echten Effektivzins, Money Factor und die wahren Kosten pro Kilometer in Sekunden.",
        "keywords": "auto,leasing,kredit,rechner,zins,APR,monatlich,rate,händler,fahrzeug,finanzierung",
        "description": """Entschlüssle den Money Factor, den dein Händler hofft, dass du übersiehst. Money Factor verwandelt die Zahlen eines Auto-Leasings oder -Kredits in die eine Zahl, die zählt: deinen echten Effektivzins.

Trage Preis, Monatsrate, Restwert und Laufzeit ein und du siehst sofort den tatsächlichen Zinssatz, plus die echten Kosten pro Kilometer über die gesamte Laufzeit.

WAS SIE KANN
• Berechnet den echten Effektivzins aus jedem Leasing-Angebot (Money Factor automatisch dekodiert)
• Berechnet den Effektivzins von Autokrediten, auch wenn der Händler den Zinssatz aufschlägt
• Kosten pro Kilometer über die Laufzeit für einen ehrlichen Vergleich
• Wechsel zwischen Leasing und Kredit mit einem Tipp
• Speichere und vergleiche Angebote verschiedener Händler
• Teile eine saubere Auswertung per Nachricht, E-Mail oder AirDrop

KOSTENLOS, PRO PER EINMALKAUF
Der Rechner ist kostenlos, ohne Werbung und ohne Tracking. Speichere bis zu 3 Angebote gratis. Money Factor Pro schaltet unbegrenzt gespeicherte Angebote mit einem einzigen Kauf frei. Kein Abo.

Datenschutz: https://sundai.us/leaseapr/privacy/
Nutzungsbedingungen: https://sundai.us/leaseapr/terms/""",
    },
    "it": {
        "subtitle": "TAEG reale su ogni auto",
        "promo": "Digita i numeri del concessionario. Vedi il TAEG reale, il money factor e il costo reale per chilometro in pochi secondi.",
        "keywords": "auto,leasing,prestito,calcolatrice,TAEG,tasso,rata,mensile,concessionario,finanziamento",
        "description": """Decifra il money factor che il concessionario spera che tu ignori. Money Factor trasforma i numeri di un leasing o di un prestito auto nell'unico dato che conta: il tuo TAEG reale.

Inserisci il prezzo, la rata mensile, il residuo e la durata, e vedrai subito il tasso di interesse reale, oltre al costo reale per chilometro su tutta la durata.

COSA FA
• Calcola il TAEG reale di qualsiasi offerta di leasing (money factor decodificato automaticamente)
• Calcola il TAEG dei prestiti auto, anche quando il concessionario aumenta il tasso
• Costo per chilometro sulla durata per confronti onesti
• Passa da Leasing a Prestito con un tocco
• Salva e confronta offerte di più concessionari
• Condividi un riepilogo pulito via SMS, email o AirDrop

GRATIS, PRO CON UN SOLO ACQUISTO
La calcolatrice è gratuita, senza pubblicità e senza tracciamento. Salva fino a 3 offerte gratis. Money Factor Pro sblocca offerte salvate illimitate con un solo acquisto. Niente abbonamenti.

Privacy: https://sundai.us/leaseapr/privacy/
Termini: https://sundai.us/leaseapr/terms/""",
    },
    "nl-NL": {
        "subtitle": "Echte rente op elke autodeal",
        "promo": "Vul de cijfers van de dealer in. Zie het echte rentepercentage, de money factor en de werkelijke kosten per kilometer in seconden.",
        "keywords": "auto,lease,private,lening,rekenmachine,rente,APR,maandelijks,dealer,financiering",
        "description": """Ontcijfer de money factor die je dealer hoopt dat je overslaat. Money Factor zet de cijfers van een leaseauto of autolening om in het ene getal dat telt: jouw echte rente.

Vul prijs, maandbedrag, restwaarde en looptijd in en je ziet direct het werkelijke rentepercentage, plus de werkelijke kosten per kilometer over de hele looptijd.

WAT HET DOET
• Berekent het echte rentepercentage van elke lease-aanbieding (money factor automatisch ontcijferd)
• Berekent de rente van autoleningen, ook wanneer de dealer marge optelt
• Kosten per kilometer over de looptijd voor een eerlijke vergelijking
• Wissel tussen Lease en Lening met één tik
• Bewaar en vergelijk aanbiedingen van meerdere dealers
• Deel een nette uitsplitsing via bericht, e-mail of AirDrop

GRATIS, PRO IS ÉÉN AANKOOP
De calculator is gratis, zonder advertenties en zonder tracking. Bewaar gratis tot 3 aanbiedingen. Money Factor Pro ontgrendelt onbeperkt bewaarde aanbiedingen met één aankoop. Geen abonnementen.

Privacybeleid: https://sundai.us/leaseapr/privacy/
Voorwaarden: https://sundai.us/leaseapr/terms/""",
    },
    "ja": {
        "subtitle": "クルマ取引の真の年率を計算",
        "promo": "ディーラーの数字を入力するだけ。実質年率、マネーファクター、1キロあたりの本当のコストが数秒でわかります。",
        "keywords": "クルマ,リース,ローン,計算機,金利,マネーファクター,月々,自動車,カーローン,カーリース",
        "description": """ディーラーが見せたくないマネーファクターを解読します。Money Factor は、リースやオートローンの数字を、本当に大事な一つの数字、つまり実質年率に変えます。

価格、月々の支払い、残価、期間を入力するだけで、実際の金利が一瞬で表示され、契約期間全体の1キロあたりの本当のコストもわかります。

機能
• 任意のリース見積もりから実質年率を逆算（マネーファクターを自動デコード）
• オートローンの年率も同様に計算。ディーラーが上乗せした金利も明らかに
• 契約期間中の1キロあたりコストで対等に比較
• タップ一つでリースとローンを切り替え
• 複数ディーラーの提案を保存して比較
• クリーンな計算結果をメッセージ、メール、AirDropで共有

無料、Proは買い切り
計算機は無料で、広告もトラッキングもありません。オファーは3件まで無料で保存できます。Money Factor Pro を一度購入すると、保存できるオファーが無制限になります。サブスク無し。

プライバシーポリシー: https://sundai.us/leaseapr/privacy/
利用規約: https://sundai.us/leaseapr/terms/""",
    },
    "ko": {
        "subtitle": "모든 자동차 거래의 실제 APR",
        "promo": "딜러의 숫자를 입력하세요. 실제 APR, 머니 팩터, 마일당 실비용을 몇 초 안에 확인합니다.",
        "keywords": "자동차,리스,오토론,계산기,금리,APR,월납,차,할부,머니팩터,오토리스",
        "description": """딜러가 못 보길 바라는 머니 팩터를 해독합니다. Money Factor는 리스나 자동차 대출 숫자를 정작 중요한 한 가지 숫자, 즉 실제 APR로 바꿔줍니다.

가격, 월납, 잔존가치, 기간을 입력하면 실제 금리가 즉시 보이고, 계약 기간 전체의 마일당 실비용도 확인할 수 있습니다.

기능
• 리스 견적에서 실제 APR을 역산 (머니 팩터 자동 해독)
• 자동차 대출 APR 동일 방식 — 딜러가 금리를 올린 경우에도 노출
• 기간 전체 마일당 비용으로 동등 비교
• 한 번의 탭으로 리스 ↔ 대출 전환
• 여러 딜러 제안을 저장하고 비교
• 깔끔한 결과를 메시지, 이메일, AirDrop으로 공유

무료, Pro는 일회 구매
계산기는 무료이며 광고와 추적이 없습니다. 견적은 3개까지 무료로 저장할 수 있습니다. Money Factor Pro는 한 번 구매로 무제한 저장을 제공합니다. 구독 없음.

개인정보처리방침: https://sundai.us/leaseapr/privacy/
이용약관: https://sundai.us/leaseapr/terms/""",
    },
    "zh-Hans": {
        "subtitle": "任何车贷的真实年化利率",
        "promo": "输入经销商给的数字。几秒钟看到真实年化利率、money factor 和每英里真实成本。",
        "keywords": "汽车,车贷,租赁,计算器,利率,APR,月供,贷款,租车,经销商",
        "description": """破解经销商希望你忽略的 money factor。Money Factor 把车辆租赁或车贷的数字，变成真正重要的那一个：你的真实年化利率。

输入价格、月供、残值和期限，立即看到实际利率，外加整个合约期间每英里的真实成本。

功能
• 从任意租赁报价反推出真实 APR（money factor 自动解码）
• 同样方式计算车贷 APR——包括经销商加价的情况
• 整个期限内的每英里成本，方便对等比较
• 一键在租赁与贷款之间切换
• 保存并对比多家经销商的报价
• 通过短信、邮件或 AirDrop 分享整洁的明细

免费使用，Pro 一次性购买
计算器免费，没有广告，没有跟踪。可免费保存最多 3 个报价。Money Factor Pro 一次购买即可无限保存报价。没有订阅。

隐私政策：https://sundai.us/leaseapr/privacy/
使用条款：https://sundai.us/leaseapr/terms/""",
    },
    "zh-Hant": {
        "subtitle": "任何車輛交易的真實年利率",
        "promo": "輸入經銷商給的數字。幾秒鐘看到真實年利率、money factor 和每英里真正成本。",
        "keywords": "汽車,租賃,車貸,計算機,利率,APR,月付,貸款,租車,經銷商",
        "description": """破解經銷商希望你忽略的 money factor。Money Factor 把汽車租賃或車貸的數字，變成真正重要的那一個：你的真實年利率。

輸入價格、月付、殘值和期限，立刻看到實際利率，再加上整個合約期內每英里的真實成本。

功能
• 從任何租賃報價反推真實 APR（money factor 自動解碼）
• 同樣方式計算車貸 APR——包括經銷商上浮利率的情況
• 整個期限內每英里成本，方便對等比較
• 一鍵在租賃與貸款之間切換
• 保存並比較多家經銷商的報價
• 透過訊息、郵件或 AirDrop 分享乾淨的明細

免費使用，Pro 一次買斷
計算機免費，沒有廣告，沒有追蹤。可免費儲存最多 3 個報價。Money Factor Pro 一次購買即可無限儲存報價。沒有訂閱。

隱私政策：https://sundai.us/leaseapr/privacy/
使用條款：https://sundai.us/leaseapr/terms/""",
    },
    "ar-SA": {
        "subtitle": "النسبة الحقيقية لأي صفقة سيارة",
        "promo": "اكتب أرقام التاجر. شاهد النسبة السنوية الحقيقية، Money Factor، والتكلفة الحقيقية لكل كيلومتر في ثوانٍ.",
        "keywords": "سيارة,تأجير,قرض,حاسبة,فائدة,APR,شهري,قسط,سيارات,معرض,تمويل",
        "description": """افكُّ شفرة Money Factor الذي يأمل التاجر أن تتجاوزه. يحول هذا التطبيق أرقام تأجير السيارة أو قرضها إلى الرقم الوحيد الذي يهم: نسبة الفائدة السنوية الحقيقية.

اكتب السعر، القسط الشهري، القيمة المتبقية، والمدة، وستظهر النسبة الحقيقية فورًا، بالإضافة إلى التكلفة الفعلية لكل كيلومتر طوال مدة العقد.

ماذا يفعل
• يحسب APR الحقيقي من أي عرض تأجير (Money Factor يُفك تلقائيًا)
• يحسب APR قروض السيارات بنفس الطريقة، حتى عندما يضيف التاجر هامشًا
• تكلفة الكيلومتر طوال المدة لمقارنة عادلة
• تبديل بين التأجير والقرض بضغطة واحدة
• حفظ ومقارنة عروض من عدة معارض
• مشاركة ملخص نظيف عبر الرسائل أو البريد أو AirDrop

مجاني، و Pro بدفعة واحدة
الحاسبة مجانية، بدون إعلانات وبدون تتبع. احفظ حتى 3 عروض مجانًا. يتيح Money Factor Pro حفظ عروض غير محدودة بعملية شراء واحدة. بدون اشتراك.

سياسة الخصوصية: https://sundai.us/leaseapr/privacy/
شروط الاستخدام: https://sundai.us/leaseapr/terms/""",
    },
    "pl": {
        "subtitle": "Realna RRSO każdej oferty auta",
        "promo": "Wpisz liczby od dealera. Zobacz prawdziwą RRSO, money factor i rzeczywisty koszt na kilometr w kilka sekund.",
        "keywords": "samochód,leasing,kredyt,kalkulator,RRSO,oprocentowanie,rata,miesięczna,dealer,auto",
        "description": """Rozszyfruj money factor, który dealer woli, żebyś pominął. Money Factor zamienia liczby z leasingu lub kredytu samochodowego w jedną liczbę, która naprawdę się liczy: twoją realną RRSO.

Wpisz cenę, ratę, wartość rezydualną i okres, a od razu zobaczysz prawdziwe oprocentowanie oraz realny koszt za kilometr przez cały okres umowy.

CO ROBI
• Wyciąga prawdziwą RRSO z każdej oferty leasingu (money factor odkodowany automatycznie)
• Liczy RRSO kredytów samochodowych tak samo — także gdy dealer dorzuca własną marżę
• Koszt na kilometr przez cały okres, żeby porównywać sprawiedliwie
• Przełączanie Leasing/Kredyt jednym dotknięciem
• Zapisywanie i porównywanie ofert różnych dealerów
• Czysty podział do udostępnienia SMS-em, mailem lub AirDrop

ZA DARMO, PRO W JEDNYM ZAKUPIE
Kalkulator jest darmowy, bez reklam i bez śledzenia. Zapisz do 3 ofert za darmo. Money Factor Pro odblokowuje nieograniczoną liczbę zapisanych ofert jednym zakupem. Bez subskrypcji.

Polityka prywatności: https://sundai.us/leaseapr/privacy/
Regulamin: https://sundai.us/leaseapr/terms/""",
    },
    "tr": {
        "subtitle": "Her araba için gerçek faiz",
        "promo": "Bayinin verdiği rakamları gir. Gerçek yıllık faizi, money factor'ı ve kilometre başına gerçek maliyeti saniyeler içinde gör.",
        "keywords": "araba,kiralama,kredi,hesaplayıcı,faiz,APR,aylık,otomobil,bayi,finansman",
        "description": """Bayinin atlamasını umduğu money factor'ı çözer. Money Factor, araba kiralama veya kredisinin sayılarını gerçekten önemli olan tek sayıya dönüştürür: senin gerçek yıllık faiz oranın.

Fiyatı, aylık ödemeyi, kalan değeri ve süreyi gir; gerçek faiz oranı anında çıksın. Sözleşme süresi boyunca kilometre başına gerçek maliyeti de görürsün.

NE YAPAR
• Herhangi bir kiralama teklifinden gerçek APR'ı geri hesaplar (money factor otomatik çözülür)
• Araba kredilerinin APR'ını aynı şekilde hesaplar — bayi marj eklemiş olsa bile
• Süre boyunca kilometre başına maliyetle adil karşılaştırma
• Tek dokunuşla Kiralama/Kredi geçişi
• Birden fazla bayinin teklifini kaydet ve karşılaştır
• Temiz özetı mesaj, e-posta veya AirDrop ile paylaş

ÜCRETSİZ, PRO TEK SEFERLİK SATIN ALMA
Hesap makinesi ücretsiz; reklam yok, takip yok. 3 teklife kadar ücretsiz kaydet. Money Factor Pro, tek bir satın almayla sınırsız teklif kaydetmeni sağlar. Abonelik yok.

Gizlilik Politikası: https://sundai.us/leaseapr/privacy/
Kullanım Koşulları: https://sundai.us/leaseapr/terms/""",
    },
    "sv": {
        "subtitle": "Verklig ränta på alla bilavtal",
        "promo": "Skriv in återförsäljarens siffror. Se den verkliga effektivräntan, money factor och verkliga kostnaden per mil på sekunder.",
        "keywords": "bil,leasing,billån,kalkylator,ränta,effektivränta,månadskostnad,återförsäljare,APR",
        "description": """Knäck den money factor som återförsäljaren hoppas att du missar. Money Factor förvandlar siffrorna i ett billeasing- eller billåneavtal till det enda nummer som spelar roll: din verkliga effektivränta.

Skriv in pris, månadskostnad, restvärde och löptid och se direkt den verkliga räntan, plus den verkliga kostnaden per mil under hela avtalet.

VAD APPEN GÖR
• Räknar fram verklig effektivränta från vilken leasingoffert som helst (money factor avkodas automatiskt)
• Räknar fram effektivräntan på billån — även när återförsäljaren lägger på en marginal
• Kostnad per mil över löptiden för rättvis jämförelse
• Växla mellan Leasing och Lån med en tryckning
• Spara och jämför erbjudanden från flera återförsäljare
• Dela en städad sammanställning via meddelande, e-post eller AirDrop

GRATIS, PRO ÄR ETT ENGÅNGSKÖP
Kalkylatorn är gratis, utan annonser och utan spårning. Spara upp till 3 erbjudanden gratis. Money Factor Pro låser upp obegränsat antal sparade erbjudanden med ett enda köp. Inga abonnemang.

Integritetspolicy: https://sundai.us/leaseapr/privacy/
Användarvillkor: https://sundai.us/leaseapr/terms/""",
    },
    "ru": {
        "subtitle": "Реальная ставка по любому авто",
        "promo": "Впиши цифры от дилера. Увидь настоящую годовую ставку, money factor и реальную стоимость за километр за секунды.",
        "keywords": "авто,лизинг,автокредит,калькулятор,ставка,APR,ежемесячно,платеж,дилер,машина",
        "description": """Разгадай money factor, который дилер надеется, что ты пропустишь. Money Factor превращает цифры лизинга или автокредита в одно число, которое действительно важно: твою реальную годовую ставку.

Введи цену, ежемесячный платёж, остаточную стоимость и срок, и сразу увидишь настоящую процентную ставку, а также реальную стоимость каждого километра за весь срок договора.

ЧТО УМЕЕТ
• Восстанавливает реальную ставку из любого лизингового предложения (money factor расшифровывается автоматически)
• Считает ставку автокредитов так же — даже когда дилер «накручивает» процент
• Стоимость километра за весь срок — для честного сравнения
• Переключение между Лизингом и Кредитом одним касанием
• Сохраняй и сравнивай предложения нескольких дилеров
• Делись чистым расчётом по СМС, почте или AirDrop

БЕСПЛАТНО, PRO — ОДНА ПОКУПКА
Калькулятор бесплатный, без рекламы и слежения. Сохраняй до 3 предложений бесплатно. Money Factor Pro открывает неограниченное сохранение предложений одной покупкой. Никаких подписок.

Конфиденциальность: https://sundai.us/leaseapr/privacy/
Условия использования: https://sundai.us/leaseapr/terms/""",
    },
}


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None):
    url = API + path
    data = json.dumps(body).encode() if body else None
    headers = {"Authorization": f"Bearer {tok}"}
    if data:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read()
            return json.loads(txt) if txt else {}
    except urllib.error.HTTPError as e:
        err = e.read().decode("utf-8", "replace")
        print(f"  HTTP {e.code} {method} {url}")
        try:
            for entry in json.loads(err).get("errors", []):
                print(f"    {entry.get('title')} · {entry.get('detail')}")
        except Exception:
            print(f"    {err}")
        raise


def find_app(tok):
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId", tok)
    return next(a["id"] for a in data["data"] if a["attributes"]["bundleId"] == BUNDLE_ID)


def editable_version(tok, app_id):
    versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?limit=10", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    for v in versions["data"]:
        if v["attributes"]["appStoreState"] in editable:
            return v["id"]
    raise SystemExit("No editable AppStoreVersion.")


def existing_locales(tok, ver_id):
    data = call("GET", f"/v1/appStoreVersions/{ver_id}/appStoreVersionLocalizations?limit=200", tok)
    return {loc["attributes"]["locale"]: loc["id"] for loc in data["data"]}


def upsert_version_locale(tok, ver_id, locale, content, existing):
    attrs = {
        "promotionalText": content["promo"],
        "keywords": content["keywords"],
        "description": content["description"],
        "marketingUrl": MARKETING,
        "supportUrl": SUPPORT,
    }
    if locale in existing:
        loc_id = existing[locale]
        call("PATCH", f"/v1/appStoreVersionLocalizations/{loc_id}", tok, body={
            "data": {
                "type": "appStoreVersionLocalizations",
                "id": loc_id,
                "attributes": attrs,
            }
        })
        return loc_id, "updated"
    else:
        attrs["locale"] = locale
        created = call("POST", "/v1/appStoreVersionLocalizations", tok, body={
            "data": {
                "type": "appStoreVersionLocalizations",
                "attributes": attrs,
                "relationships": {
                    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}}
                }
            }
        })
        return created["data"]["id"], "created"


def editable_app_info(tok, app_id):
    infos = call("GET", f"/v1/apps/{app_id}/appInfos?limit=10", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED"}
    for i in infos["data"]:
        if i["attributes"]["state"] in editable:
            return i["id"]
    return infos["data"][0]["id"]


def existing_info_locales(tok, info_id):
    data = call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=200", tok)
    return {loc["attributes"]["locale"]: loc["id"] for loc in data["data"]}


def upsert_info_locale(tok, info_id, locale, content, existing, app_name="Money Factor: Lease & Loan"):
    """Upsert AppInfoLocalization with name + subtitle for this locale."""
    attrs = {
        "name": app_name,
        "subtitle": content["subtitle"],
    }
    if locale in existing:
        loc_id = existing[locale]
        call("PATCH", f"/v1/appInfoLocalizations/{loc_id}", tok, body={
            "data": {
                "type": "appInfoLocalizations",
                "id": loc_id,
                "attributes": attrs,
            }
        })
        return loc_id, "updated"
    else:
        attrs["locale"] = locale
        created = call("POST", "/v1/appInfoLocalizations", tok, body={
            "data": {
                "type": "appInfoLocalizations",
                "attributes": attrs,
                "relationships": {
                    "appInfo": {"data": {"type": "appInfos", "id": info_id}}
                }
            }
        })
        return created["data"]["id"], "created"


def main():
    tok = token()
    print("Finding app + version…")
    app_id = find_app(tok)
    ver_id = editable_version(tok, app_id)
    info_id = editable_app_info(tok, app_id)
    print(f"  app={app_id} version={ver_id} appInfo={info_id}")

    existing_ver = existing_locales(tok, ver_id)
    existing_info = existing_info_locales(tok, info_id)
    print(f"  existing version-locales: {sorted(existing_ver.keys())}")
    print(f"  existing info-locales: {sorted(existing_info.keys())}")

    # Pass 1: version-level localizations (description, promo, keywords)
    for locale, content in L.items():
        try:
            _, vstatus = upsert_version_locale(tok, ver_id, locale, content, existing_ver)
            print(f"  ver  ✓ {locale:10s} {vstatus}")
        except Exception as e:
            print(f"  ver  ✗ {locale:10s} FAILED: {e}")

    # ASC auto-creates appInfoLocalizations when a version locale is added.
    # Re-fetch the set so we PATCH instead of POST.
    existing_info = existing_info_locales(tok, info_id)

    # Pass 2: app-info-level localizations (name + subtitle)
    for locale, content in L.items():
        try:
            _, istatus = upsert_info_locale(tok, info_id, locale, content, existing_info)
            print(f"  info ✓ {locale:10s} {istatus}")
        except Exception as e:
            print(f"  info ✗ {locale:10s} FAILED: {e}")

    print()
    print(f"Done. {len(L)} locales processed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
