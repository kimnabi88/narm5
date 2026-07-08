local ADDON_NAME = ...

local NARM = CreateFrame("Frame")
local SLOT_NAMES = {
    "HeadSlot",
    "NeckSlot",
    "ShoulderSlot",
    "BackSlot",
    "ChestSlot",
    "ShirtSlot",
    "TabardSlot",
    "WristSlot",
    "HandsSlot",
    "WaistSlot",
    "LegsSlot",
    "FeetSlot",
    "Finger0Slot",
    "Finger1Slot",
    "Trinket0Slot",
    "Trinket1Slot",
    "MainHandSlot",
    "SecondaryHandSlot",
    "RangedSlot",
}

local ENCHANT_SLOTS = {
    [3] = true,  -- Shoulder
    [5] = true,  -- Chest
    [7] = true,  -- Legs
    [8] = true,  -- Feet
    [9] = true,  -- Wrist
    [10] = true, -- Hands
    [15] = true, -- Back
    [16] = true, -- Main hand
    [17] = true, -- Off hand
}

local IGNORE_AVERAGE_SLOTS = {
    [4] = true,  -- Shirt
    [19] = true, -- Tabard
}

local LEFT_SLOTS = {
    HeadSlot = true,
    NeckSlot = true,
    ShoulderSlot = true,
    BackSlot = true,
    ChestSlot = true,
    ShirtSlot = true,
    TabardSlot = true,
    WristSlot = true,
}

local qualityColors = ITEM_QUALITY_COLORS or {}
local scanTip = CreateFrame("GameTooltip", "NARMScanTooltip", nil, "GameTooltipTemplate")
scanTip:SetOwner(UIParent, "ANCHOR_NONE")

local emptySocketNames = {}
for _, value in pairs(_G) do
    if type(value) == "string" and value:find("EMPTY_SOCKET_", 1, true) then
        emptySocketNames[#emptySocketNames + 1] = value
    end
end

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99나비장비확인|r: " .. message)
end

local function Defaults()
    if type(NARM_DB) ~= "table" then
        NARM_DB = {}
    end
    if NARM_DB.enabled == nil then
        NARM_DB.enabled = true
    end
    if NARM_DB.showItemLevel == nil then
        NARM_DB.showItemLevel = true
    end
    if NARM_DB.showEnchant == nil then
        NARM_DB.showEnchant = true
    end
    if NARM_DB.showGems == nil then
        NARM_DB.showGems = true
    end
end

local function GetItemLevel(link)
    if not link then
        return nil
    end
    if type(GetDetailedItemLevelInfo) == "function" then
        local itemLevel = GetDetailedItemLevelInfo(link)
        if itemLevel then
            return itemLevel
        end
    end
    local _, _, _, itemLevel = GetItemInfo(link)
    return itemLevel
end

local function GetLinkFields(link)
    local payload = link and link:match("item:([%-?%d:]+)")
    if not payload then
        return nil
    end

    local fields = {}
    for field in payload:gmatch("([^:]+)") do
        fields[#fields + 1] = tonumber(field) or 0
    end
    return fields
end

local function HasEnchant(link)
    local fields = GetLinkFields(link)
    return fields and fields[2] and fields[2] ~= 0
end

local function CountLinkGems(link)
    local fields = GetLinkFields(link)
    if not fields then
        return 0
    end

    local count = 0
    for index = 3, 6 do
        if fields[index] and fields[index] ~= 0 then
            count = count + 1
        end
    end
    return count
end

local function ScanItem(unit, slotID)
    local hasEmptySocket = false
    local socketCount = 0

    scanTip:ClearLines()
    scanTip:SetInventoryItem(unit, slotID)

    for index = 1, scanTip:NumLines() do
        local line = _G["NARMScanTooltipTextLeft" .. index]
        local text = line and line:GetText()
        if text then
            local matchedSocket = false
            for _, socketName in ipairs(emptySocketNames) do
                if text:find(socketName, 1, true) then
                    socketCount = socketCount + 1
                    hasEmptySocket = true
                    matchedSocket = true
                    break
                end
            end
            if not matchedSocket and (text:find("보석 홈") or text:find("Socket")) then
                socketCount = socketCount + 1
            end
        end
    end

    return hasEmptySocket, socketCount
end

local function EnsureOverlay(slot)
    if slot.NARMOverlay then
        return slot.NARMOverlay
    end

    local overlay = CreateFrame("Frame", nil, slot)
    overlay:SetAllPoints(slot)
    overlay:SetFrameLevel(slot:GetFrameLevel() + 10)
    overlay:EnableMouse(false)

    overlay.level = overlay:CreateFontString(nil, "OVERLAY")
    overlay.level:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    overlay.level:SetShadowOffset(1, -1)
    overlay.level:SetPoint("TOP", slot, "TOP", 0, -1)

    overlay.enchant = overlay:CreateFontString(nil, "OVERLAY")
    overlay.enchant:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    overlay.enchant:SetShadowOffset(1, -1)
    overlay.enchant:SetPoint("BOTTOM", slot, "BOTTOM", 0, 10)

    overlay.gems = overlay:CreateFontString(nil, "OVERLAY")
    overlay.gems:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    overlay.gems:SetShadowOffset(1, -1)
    overlay.gems:SetPoint("BOTTOM", slot, "BOTTOM", 0, 0)

    overlay.border = overlay:CreateTexture(nil, "OVERLAY")
    overlay.border:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    overlay.border:SetBlendMode("ADD")
    overlay.border:SetAlpha(0.65)
    overlay.border:SetPoint("CENTER", slot, "CENTER", 0, 0)
    overlay.border:SetSize(67, 67)

    slot.NARMOverlay = overlay
    return overlay
end

local function ClearSlot(slot)
    local overlay = slot and EnsureOverlay(slot)
    if overlay then
        overlay.level:SetText("")
        overlay.enchant:SetText("")
        overlay.gems:SetText("")
        overlay.border:SetVertexColor(1, 1, 1, 0)
    end
end

local function UpdateSlot(slotName)
    local slot = _G["Character" .. slotName]
    if not slot or not slot.GetID then
        return
    end

    local overlay = EnsureOverlay(slot)
    local slotID = slot:GetID()
    local link = GetInventoryItemLink("player", slotID)

    if not NARM_DB.enabled or not link then
        ClearSlot(slot)
        return
    end

    local _, _, rarity = GetItemInfo(link)
    local color = qualityColors[rarity or 1] or NORMAL_FONT_COLOR
    local itemLevel = GetItemLevel(link)

    if NARM_DB.showItemLevel and itemLevel and itemLevel > 1 then
        overlay.level:SetText((color.hex or "|cffffffff") .. itemLevel .. "|r")
    else
        overlay.level:SetText("")
    end

    if rarity and rarity > 1 then
        overlay.border:SetVertexColor(color.r or 1, color.g or 1, color.b or 1, 0.65)
    else
        overlay.border:SetVertexColor(1, 1, 1, 0)
    end

    if NARM_DB.showEnchant and ENCHANT_SLOTS[slotID] and not HasEnchant(link) then
        overlay.enchant:SetText("|cffff4040마부 없음|r")
    else
        overlay.enchant:SetText("")
    end

    local gemCount = CountLinkGems(link)
    local hasEmptySocket, socketCount = ScanItem("player", slotID)
    if NARM_DB.showGems and (hasEmptySocket or socketCount > gemCount) then
        overlay.gems:SetText("|cffffd200보석 필요|r")
    elseif NARM_DB.showGems and gemCount > 0 then
        overlay.gems:SetText("|cff40ff40보석 " .. gemCount .. "|r")
    else
        overlay.gems:SetText("")
    end
end

function NARM:Update()
    if not PaperDollFrame then
        return
    end

    local total, count = 0, 0
    for _, slotName in ipairs(SLOT_NAMES) do
        UpdateSlot(slotName)

        local slot = _G["Character" .. slotName]
        local slotID = slot and slot.GetID and slot:GetID()
        local link = slotID and GetInventoryItemLink("player", slotID)
        local itemLevel = GetItemLevel(link)
        if link and itemLevel and itemLevel > 1 and not IGNORE_AVERAGE_SLOTS[slotID] then
            total = total + itemLevel
            count = count + 1
        end
    end

    if self.averageText then
        if NARM_DB.enabled and count > 0 then
            if self.averageFrame then
                self.averageFrame:Show()
            end
            self.averageText:SetText("|cffffd200평균 아이템 레벨:|r " .. string.format("%.1f", total / count))
        else
            self.averageText:SetText("")
            if self.averageFrame then
                self.averageFrame:Hide()
            end
        end
    end
end

function NARM:CreateToggle()
    if self.toggle then
        return
    end

    local anchor = CharacterWristSlot or PaperDollFrame
    local toggle = CreateFrame("CheckButton", "NARMCharacterToggle", PaperDollFrame, "UICheckButtonTemplate")
    toggle:SetSize(24, 24)
    toggle:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", -4, -8)
    toggle:SetScript("OnClick", function(button)
        NARM_DB.enabled = button:GetChecked() and true or false
        NARM:Update()
        Print(NARM_DB.enabled and "표시를 켰습니다." or "표시를 껐습니다.")
    end)
    _G[toggle:GetName() .. "Text"]:SetText("장비 정보 표시")
    _G[toggle:GetName() .. "Text"]:SetTextColor(1, 0.82, 0)

    local averageFrame = CreateFrame("Frame", "NARMAverageFrame", CharacterFrame or PaperDollFrame)
    averageFrame:SetSize(180, 24)
    averageFrame:SetFrameStrata("HIGH")
    averageFrame:SetFrameLevel((PaperDollFrame:GetFrameLevel() or 1) + 80)
    averageFrame:EnableMouse(false)
    averageFrame:SetPoint("TOP", CharacterModelFrame or PaperDollFrame, "TOP", 0, -10)

    local average = averageFrame:CreateFontString(nil, "OVERLAY")
    average:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    average:SetJustifyH("CENTER")
    average:SetAllPoints(averageFrame)

    self.toggle = toggle
    self.averageFrame = averageFrame
    self.averageText = average
end

function NARM:SetEnabled(enabled)
    NARM_DB.enabled = enabled and true or false
    if self.toggle then
        self.toggle:SetChecked(NARM_DB.enabled)
    end
    self:Update()
end

function NARM:PrintHelp()
    Print("/narm - 표시 켜기/끄기")
    Print("/narm on - 표시 켜기")
    Print("/narm off - 표시 끄기")
    Print("/narm ilvl - 아이템 레벨 표시 켜기/끄기")
    Print("/narm enchant - 마부 표시 켜기/끄기")
    Print("/narm gem - 보석 표시 켜기/끄기")
end

function NARM:HandleSlash(message)
    message = (message or ""):lower()
    if message == "on" then
        self:SetEnabled(true)
    elseif message == "off" then
        self:SetEnabled(false)
    elseif message == "ilvl" then
        NARM_DB.showItemLevel = not NARM_DB.showItemLevel
        self:Update()
        Print("아이템 레벨 표시: " .. (NARM_DB.showItemLevel and "켜짐" or "꺼짐"))
    elseif message == "enchant" or message == "마부" then
        NARM_DB.showEnchant = not NARM_DB.showEnchant
        self:Update()
        Print("마법부여 표시: " .. (NARM_DB.showEnchant and "켜짐" or "꺼짐"))
    elseif message == "gem" or message == "보석" then
        NARM_DB.showGems = not NARM_DB.showGems
        self:Update()
        Print("보석 표시: " .. (NARM_DB.showGems and "켜짐" or "꺼짐"))
    elseif message == "help" or message == "도움말" then
        self:PrintHelp()
    else
        self:SetEnabled(not NARM_DB.enabled)
    end
end

NARM:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        Defaults()
        SLASH_NARM1 = "/narm"
        SlashCmdList.NARM = function(message)
            NARM:HandleSlash(message)
        end
    elseif event == "PLAYER_LOGIN" then
        self:CreateToggle()
        self.toggle:SetChecked(NARM_DB.enabled)
        self:Update()
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_AVG_ITEM_LEVEL_UPDATE" then
        self:Update()
    elseif event == "UNIT_INVENTORY_CHANGED" and arg1 == "player" then
        self:Update()
    end
end)

NARM:RegisterEvent("ADDON_LOADED")
NARM:RegisterEvent("PLAYER_LOGIN")
NARM:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
NARM:RegisterEvent("UNIT_INVENTORY_CHANGED")
NARM:RegisterEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")

if type(hooksecurefunc) == "function" and type(PaperDollItemSlotButton_Update) == "function" then
    hooksecurefunc("PaperDollItemSlotButton_Update", function()
        if NARM_DB then
            NARM:Update()
        end
    end)
end
