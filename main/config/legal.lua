-- main/config/legal.lua
local retention = require("config.retention")

local exports = {
    policy_version = "1.1",
    policy_date = "05.12.2026",
    age_min = 16,
    site_url = "https://nesworld.ru",
    privacy_path = "/privacy.html",
    terms_path = "/term.html",
    operator = {
        name = "Диль Максим Юрьевич",
        inn = "341011899762",
        address = "г. Волгоград",
        email_privacy = "stimorWorld@gmail.com",
        email_legal = "stimorWorld@gmail.com",
        dpo = "Диль Максим Юрьевич",
        telegram = "https://t.me/stimorWorld"
    },
    third_parties = {
        hosting = "не привлекается: данные размещаются на собственном сервере Оператора на территории Российской Федерации",
        email = "собственный сервис отправки писем Оператора (on-premise, Российская Федерация), сторонние рассылочные сервисы не привлекаются",
        captcha = "собственный сервис капчи Оператора (on-premise, Российская Федерация), данные не покидают контур Оператора",
        telegram = "Telegram (Telegram Messenger Inc., юрисдикция — Объединённые Арабские Эмираты), только при добровольной привязке Telegram или Chat ID; передача является трансграничной",
        payment = "Boosty — сервис приёма платежей при оплате премиум-статуса; платёжные данные вводятся на стороне Boosty и Оператору не передаются, Оператор получает только сведения о факте, дате и сумме платежа"
    },
    refund = {
        days = 14,
        payout_days = 10
    },
    retention = retention
}

return exports