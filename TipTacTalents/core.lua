local gtt = GameTooltip;
local GetTalentTabInfo = GetTalentTabInfo;

-- Locals
local ttt = CreateFrame("Frame","TipTacTalents");
local cache = {};
local current = {};
local TALENTS_PREFIX = TALENTS..":|cffffffff ";
local CACHE_SIZE = 25;		-- Change cache size here (Default 25)
local TXT_NO_TALENTS, TXT_LOADING = "No Talents", "Loading...";
if (GetLocale() == "ruRU") then
	TXT_NO_TALENTS, TXT_LOADING = "Нет талантов", "Загрузка...";
end

-- Allow these to be accessed through other addons
ttt.cache = cache;
ttt.current = current;

-- GatherTalents
local requestAt, timeoutAt;
local lastRequest = -2;

local function StopInspect()
	requestAt, timeoutAt = nil, nil;
	ttt:UnregisterEvent("INSPECT_READY");
	ttt:Hide();
end

local function Reset()
	StopInspect();
	wipe(current);
end

local function GetFrameUnit(frame)
	if (frame and not (frame.IsForbidden and frame:IsForbidden())) then
		local unit = frame.unit or (frame.GetAttribute and frame:GetAttribute("unit"));
		if (type(unit) == "string" and UnitExists(unit)) then return unit; end
	end
end

local function GetUnit()
	if (gtt.IsForbidden and gtt:IsForbidden()) then return; end
	local _, unit = gtt:GetUnit();
	local ownerUnit = GetFrameUnit(gtt:GetOwner());
	if (ownerUnit and (not unit or UnitIsUnit(unit, ownerUnit))) then return ownerUnit; end
	if (not unit) then
		unit = GetFrameUnit(GetMouseFocus());
	end
	if (not unit and UnitExists("mouseover")) then
		unit = "mouseover";
	end
	if (type(unit) == "string" and UnitExists(unit)) then return unit; end
end

local function IsCurrent()
	local unit = GetUnit();
	return current.guid and unit and UnitGUID(unit) == current.guid and
		UnitGUID(current.unit) == current.guid and not gtt.fadeOut and
		not (TipTac_Config and TipTac_Config.showTalents == false);
end

local function CanRequest()
	return IsCurrent() and not (InspectFrame and InspectFrame:IsShown()) and
		not (Examiner and Examiner:IsShown()) and CanInspect(current.unit);
end

local function CacheSize()
	local size = tonumber(TipTac_Config and TipTac_Config.talentCacheSize) or CACHE_SIZE;
	return math.max(0, math.min(50, math.floor(size)));
end

local function FormatTalents()
	local points = current[1].."/"..current[2].."/"..current[3];
	local mode = TipTac_Config and TipTac_Config.talentFormat;
	if (current[1] + current[2] + current[3] == 0) then
		return TXT_NO_TALENTS;
	elseif (mode == 2) then
		return current.tree;
	elseif (mode == 3) then
		return points;
	end
	return current.tree.." ("..points..")";
end

local function SetLine(text, add)
	if (not IsCurrent()) then return end
	for i = 2, gtt:NumLines() do
		local line = _G["GameTooltipTextLeft"..i];
		local value = line and line:GetText();
		if (value and value:sub(1, #TALENTS_PREFIX) == TALENTS_PREFIX) then
			line:SetText(TALENTS_PREFIX..text.."|r");
			if (gtt:IsShown()) then gtt:Show(); end
			return;
		end
	end
	if (add) then gtt:AddLine(TALENTS_PREFIX..text.."|r"); end
end

local function GatherTalents(inspect)
	local group = GetActiveTalentGroup(inspect);
	if (not group or group < 1 or (GetNumTalentTabs(inspect) or 0) < 3) then return end
	local names, points = {}, {};
	local best = 1;
	for i = 1, 3 do
		local name, _, spent = GetTalentTabInfo(i, inspect, false, group);
		if (not name or type(spent) ~= "number") then return end
		names[i], points[i] = name, spent;
		if (spent > points[best]) then best = i; end
	end
	current[1], current[2], current[3] = unpack(points);
	current.tree = names[best];
	current.format = FormatTalents();
	SetLine(current.format, not inspect);
	if (inspect) then
		for i = #cache, 1, -1 do
			if (cache[i].guid == current.guid) then tremove(cache, i); end
		end
		local size = CacheSize();
		if (size > 0) then cache[#cache + 1] = CopyTable(current); end
		while (#cache > size) do tremove(cache, 1); end
	end
	return true;
end

ttt:SetScript("OnEvent",function(self, event, guid)
	if (event == "PLAYER_TALENT_UPDATE") then
		if (IsCurrent() and UnitIsUnit(current.unit,"player")) then GatherTalents(false); end
	elseif (event == "INSPECT_READY" and guid == current.guid and timeoutAt) then
		StopInspect();
		if (not CanRequest() or not GatherTalents(true)) then SetLine(current.format or UNKNOWN); end
	end
end);

ttt:SetScript("OnUpdate",function()
	local now = GetTime();
	if (not CanRequest() or (timeoutAt and now >= timeoutAt)) then
		StopInspect();
		if (not current.format) then SetLine(UNKNOWN); end
	elseif (requestAt and now >= requestAt) then
		requestAt, timeoutAt, lastRequest = nil, now + 5, now;
		ttt:RegisterEvent("INSPECT_READY");
		NotifyInspect(current.unit);
	end
end);

ttt:Hide();
ttt:RegisterEvent("PLAYER_TALENT_UPDATE");
gtt:HookScript("OnTooltipCleared", Reset);
gtt:HookScript("OnHide", Reset);
gtt:HookScript("OnTooltipSetUnit",function(self)
	Reset();
	if (TipTac_Config and TipTac_Config.showTalents == false) then return end
	local unit = GetUnit();
	if (not unit or not UnitIsPlayer(unit)) then return end
	local level = UnitLevel(unit);
	if (not level or (level < 10 and level ~= -1)) then return end
	current.name, current.unit, current.guid = UnitName(unit), unit, UnitGUID(unit);
	if (not current.guid) then return end
	if (UnitIsUnit(unit,"player")) then
		GatherTalents(false);
		return;
	end
	local size = CacheSize();
	while (#cache > size) do tremove(cache, 1); end
	for _, entry in ipairs(cache) do
		if (entry.guid == current.guid) then
			current[1], current[2], current[3] = entry[1], entry[2], entry[3];
			current.tree = entry.tree;
			current.format = FormatTalents();
			SetLine(current.format, true);
			break;
		end
	end
	if (CanRequest()) then
		if (not current.format) then SetLine(TXT_LOADING, true); end
		requestAt = math.max(GetTime() + 0.2, lastRequest + 2);
		ttt:Show();
	end
end);
