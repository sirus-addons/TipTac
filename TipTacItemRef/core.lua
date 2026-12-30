-- Options
local itemRef = CreateFrame("Frame","TipTacItemRef");
local pendingLink, pendingID;
local TXT_ITEM_LEVEL, TXT_ITEM_ID = "Item Level", "Item ID";

local TXT_SPELL_ID, TXT_CRITERIA, TXT_OF = "Spell ID", "Achievement Criteria", "of";
if (GetLocale() == "ruRU") then
	TXT_ITEM_LEVEL, TXT_ITEM_ID = "Уровень предмета", "ID предмета";
	TXT_SPELL_ID, TXT_CRITERIA, TXT_OF = "ID заклинания", "Критерии достижения", "из";
end
local function Enabled(key, default)
	if (type(TipTac_Config) == "table" and TipTac_Config[key] ~= nil) then return TipTac_Config[key] end
	return default;
end

-- Tables
local TipTypeFuncs = {};
local criteriaList = {};

-- Returns colored text string
local function BoolCol(bool)
	return (bool and "|cff80ff80" or "|cffff8080");
end

--------------------------------------------------------------------------------------------------------
--                                            Create Extras                                           --
--------------------------------------------------------------------------------------------------------

local tipIcon = ItemRefTooltip:CreateTexture(nil,"BACKGROUND");
tipIcon:SetPoint("TOPRIGHT",ItemRefTooltip,"TOPLEFT",0,-2.5);
tipIcon:SetWidth(42);
tipIcon:SetHeight(42);
tipIcon:Hide();

local tipCount = ItemRefTooltip:CreateFontString(nil,"ARTWORK","NumberFontNormal");
tipCount:SetPoint("BOTTOMRIGHT",tipIcon,"BOTTOMRIGHT",-3,3);
tipCount:SetJustifyH("RIGHT");

--------------------------------------------------------------------------------------------------------
--                                         Tip Type Functions                                         --
--------------------------------------------------------------------------------------------------------

-- item
local function ClearIcon()
	pendingLink, pendingID = nil, nil;
	itemRef:UnregisterEvent("GET_ITEM_INFO_RECEIVED");
	tipIcon:Hide();
	tipCount:SetText("");
end

function TipTypeFuncs.item(tip,refString,id,received)
	local name, _, _, level, _, _, _, count, _, texture = GetItemInfo(refString);
	if (not name) then
		if (not received) then
			pendingLink, pendingID = refString, id;
			itemRef:RegisterEvent("GET_ITEM_INFO_RECEIVED");
		end
		return;
	end
	tipCount:SetText(count and count > 1 and (count == 0x7FFFFFFF and "#" or count) or "");
	if (texture) then
		tipIcon:SetTexture(texture);
		tipIcon:Show();
	end
	if (level and Enabled("showItemLevelAndId",false)) then
		tip:AddLine(TXT_ITEM_LEVEL..": "..level..", "..TXT_ITEM_ID..": "..id,0.2,0.6,1);
		tip:Show();
	end
end

itemRef:SetScript("OnEvent",function(self,event,id,success)
	if (id ~= pendingID or not pendingLink) then return end
	local link = pendingLink;
	ClearIcon();
	local tip = ItemRefTooltip;
	if (success == false or not tip:IsShown() or tip:NumLines() == 0) then return end
	local _, active = tip:GetItem();
	if (not active or tonumber(active:match("item:(%d+)")) == id) then
		TipTypeFuncs.item(tip,link,id,true);
	end
end);
ItemRefTooltip:HookScript("OnHide",ClearIcon);
ItemRefTooltip:HookScript("OnTooltipCleared",ClearIcon);

-- spell
function TipTypeFuncs.spell(tip,refString,id)
	local name, rank, icon = GetSpellInfo(id);
	if (not name or not icon) then return end
	tipIcon:SetTexture(icon);
	tipIcon:Show();
	if (Enabled("showSpellIdAndRank",true)) then
		tip:AddLine(TXT_SPELL_ID..": "..id..(rank and rank ~= "" and ", "..rank or ""),0.2,0.6,1);
		tip:Show();
	end
end

-- achievement
function TipTypeFuncs.achievement(tip,refString,id)
	local guid, completed = refString:match("^achievement:%d+:([^:]+):(%d)");
	local _, title, points, _, _, _, _, description, _, icon, reward = GetAchievementInfo(id);
	if (not title) then return end
	local function ShowIcon()
		if (tip == ItemRefTooltip and icon) then
			tipCount:SetText(points or "");
			tipIcon:SetTexture(icon);
			tipIcon:Show();
		end
	end
	local catId = GetAchievementCategory(id);
	if (not guid or not catId or not Enabled("modifyAchievementTips",true) or tip:NumLines() < 3) then
		ShowIcon();
		return;
	end
	local player = UnitGUID("player");
	local isPlayer = player and player:gsub("^0[xX]",""):lower() == guid:gsub("^0[xX]",""):lower();
	local category, catParent = GetCategoryInfo(catId);
	if (not category) then ShowIcon(); return end
	local seen = {[catId] = true};
	while (catParent and catParent > 0 and not seen[catParent]) do
		seen[catParent] = true;
		local name, parent = GetCategoryInfo(catParent);
		if (not name) then break end
		category = name.." - "..category;
		catParent = parent;
	end

	wipe(criteriaList);
	local criteriaComplete = 0;
	local left, right, leftText, rightText;
	for i = 6, tip:NumLines() do
		left, right = tip:GetLine(i);
		leftText = left and left:GetText();
		rightText = right and right:IsShown() and right:GetText();
		if (leftText and leftText ~= " ") then
			criteriaList[#criteriaList + 1] = { label = leftText, done = left:GetTextColor() < 0.5 };
			if (criteriaList[#criteriaList].done) then
				criteriaComplete = (criteriaComplete + 1);
			end
		end
		if (rightText and rightText ~= " ") then
			criteriaList[#criteriaList + 1] = { label = rightText, done = right:GetTextColor() < 0.5 };
			if (criteriaList[#criteriaList].done) then
				criteriaComplete = (criteriaComplete + 1);
			end
		end
	end
	-- Cache Info
	local line = tip:GetLine(3);
	local complete = line and line:GetText();
	local count = GetAchievementNumCriteria(id) or 0;
	if (not complete or #criteriaList > count) then ShowIcon(); return end

	tip:ClearLines();
	local stat = isPlayer and GetStatistic(id);
	if (stat and stat ~= "0" and stat ~= "--") then
		tip:AddDoubleLine(title,stat,nil,nil,nil,1,1,1);
	else
		tip:AddLine(title);
	end
	tip:AddLine("<"..category..">");
	if (reward and reward ~= "") then
		tip:AddLine(reward,0.2,0.6,1);
	end
	if (description and description ~= "") then tip:AddLine(description,1,1,1,1); end
	tip:AddLine(BoolCol(completed == "1")..complete);
	if (#criteriaList > 0) then
		tip:AddLine(" ");
		tip:AddLine(TXT_CRITERIA.." |cffffffff"..criteriaComplete.."|r "..TXT_OF.." |cffffffff"..#criteriaList);
		local r1, g1, b1, r2, g2, b2;
		local myDone1, myDone2;
		for i = 1, #criteriaList, 2 do
			r1, g1, b1 = (criteriaList[i].done and 0.25 or 0.5), (criteriaList[i].done and 0.75 or 0.5), (criteriaList[i].done and 0.25 or 0.5);
			if (criteriaList[i + 1]) then
				r2, g2, b2 = (criteriaList[i + 1].done and 0.25 or 0.5), (criteriaList[i + 1].done and 0.75 or 0.5), (criteriaList[i + 1].done and 0.25 or 0.5);
			end
			if (not isPlayer) then
				myDone1 = select(3,GetAchievementCriteriaInfo(id,i));
				if (criteriaList[i + 1]) then myDone2 = select(3,GetAchievementCriteriaInfo(id,i + 1)); end
			end
			local text = (isPlayer and "" or BoolCol(myDone1).."*|r")..criteriaList[i].label;
			if (criteriaList[i + 1]) then
				tip:AddDoubleLine(text,criteriaList[i + 1].label..(isPlayer and "" or BoolCol(myDone2).."*|r"),r1,g1,b1,r2,g2,b2);
			else
				tip:AddLine(text,r1,g1,b1);
			end
		end
	end
	ShowIcon();
	tip:Show();
end

--------------------------------------------------------------------------------------------------------
--                                         HOOK: SetHyperlink                                         --
--------------------------------------------------------------------------------------------------------

-- HOOK: ItemRefTooltip + GameTooltip: SetHyperlink
local function SetHyperlink_Hook(self,refString)
	if (self == ItemRefTooltip) then ClearIcon(); end
	if (type(refString) ~= "string" or (self.IsForbidden and self:IsForbidden())) then return end
	local link = refString:match("|H([^|]+)|h") or refString;
	local kind, id = link:match("^([%a_]+):(%d+)");
	if (kind == "enchant") then kind = "spell"; end
	if (not id or not TipTypeFuncs[kind] or (kind ~= "achievement" and self ~= ItemRefTooltip)) then return end
	if (self:NumLines() > 0 or kind == "item") then
		TipTypeFuncs[kind](self,link,tonumber(id));
	end
end

hooksecurefunc(GameTooltip,"SetHyperlink",SetHyperlink_Hook);
hooksecurefunc(ItemRefTooltip,"SetHyperlink",SetHyperlink_Hook);