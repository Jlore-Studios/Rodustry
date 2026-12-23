--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/Styles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The interface's styles. Each is nil until load(), which needs Tex, Icon and Fonts loaded. Tex.loadStyles() then gives a
-- scene the ones named default.
--
-- A last letter is what the style is for: b a button, t a text button, i an image button. What some are like:
--   defaultt: Default text button style - gray corners at 45 degrees.
--   flatt: Flat, square, opaque.
--   grayt: Flat, square, opaque, gray.
--   flatTogglet: Flat, square, toggleable.
--   flatBordert: Flat, square, gray border.
--   nonet: No background whatsoever, only text.
--   logicTogglet: Similar to flatToggle, but slightly tweaked for logic.
--   flatToggleMenut: Similar to flatToggle, but with a transparent base background.
--   togglet: Toggle variant of default style.
--   cleart: Partially transparent square button.
--   clearTogglet: Clear, square, orange border, toggleable.
--   fullTogglet: Similar to flatToggle, but without a darker border.
--   squareTogglet: Toggle-able version of flatBorder.
--   logict: Special square button for logic dialogs.
--   defaulti: Default image button style - gray corners at 45 degrees.
--   nodei: Used for research nodes in the tech tree.
--   emptyi: No background, tints the image itself when hovered.
--   emptyTogglei: Toggleable variant of emptyi
--   selecti: Displays border around image when selected; used in placement fragment.
--   logici: Pure black version of emptyi, used for logic toolbar.
--   geni: Used for toolbar in map generation filters.
--   grayi: Gray, toggleable, no background.
--   graySquarei: Gray square background, standard behavior. Equivalent to grayt.
--   flati: Flat, square, black background.
--   squarei: Square border.
--   squareTogglei: Square border, toggleable.
--   grayTogglei: Square border, toggleable.
--   clearNonei: No background unless focused, no border.
--   cleari: Partially transparent black background.
--   clearTogglei: Toggleable variant of cleari.
--   clearNoneTogglei: clearNone, but toggleable.
local Button = require("../arc/scene/ui/Button")
local CheckBox = require("../arc/scene/ui/CheckBox")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Dialog = require("../arc/scene/ui/Dialog")
local Fonts = require("./Fonts")
local Icon = require("../gen/Icon")
local ImageButton = require("../arc/scene/ui/ImageButton")
local Label = require("../arc/scene/ui/Label")
local NinePatch = require("../arc/graphics/g2d/NinePatch")
local Num = require("../java/Num")
local Pal = require("../graphics/Pal")
local ScaledNinePatchDrawable = require("../arc/scene/style/ScaledNinePatchDrawable")
local ScrollPane = require("../arc/scene/ui/ScrollPane")
local Slider = require("../arc/scene/ui/Slider")
local Tex = require("../gen/Tex")
local TextButton = require("../arc/scene/ui/TextButton")
local TextField = require("../arc/scene/ui/TextField")
local TreeElement = require("../arc/scene/ui/TreeElement")

local f32 = Num.f32

local ButtonStyle = (Button :: any).ButtonStyle
local CheckBoxStyle = (CheckBox :: any).CheckBoxStyle
local DialogStyle = (Dialog :: any).DialogStyle
local ImageButtonStyle = (ImageButton :: any).ImageButtonStyle
local LabelStyle = (Label :: any).LabelStyle
local ScrollPaneStyle = (ScrollPane :: any).ScrollPaneStyle
local SliderStyle = (Slider :: any).SliderStyle
local TextButtonStyle = (TextButton :: any).TextButtonStyle
local TextFieldStyle = (TextField :: any).TextFieldStyle
local TreeStyle = (TreeElement :: any).TreeStyle

local Styles = {} :: any

-- A new style with these fields.
local function styled(class: any, fields: { [string]: any }): any
	local style = class.new()
	for name, value in fields do
		style[name] = value
	end
	return style
end

-- flat-down-base, scaled, with no margins and no size of its own.
local FlatDown: any = setmetatable({}, ScaledNinePatchDrawable)
FlatDown.__index = FlatDown
function FlatDown.getLeftWidth(): number
	return 0
end
function FlatDown.getRightWidth(): number
	return 0
end
function FlatDown.getTopHeight(): number
	return 0
end
function FlatDown.getBottomHeight(): number
	return 0
end

local function createFlatDown(): any
	local region = (Core.atlas :: any):find("flat-down-base")
	local splits = region.splits

	local copy = ScaledNinePatchDrawable.new((NinePatch :: any).new(region, splits[1], splits[2], splits[3], splits[4]))
	setmetatable(copy, FlatDown)
	copy:setMinWidth(0)
	copy:setMinHeight(0)
	copy:setTopHeight(0)
	copy:setRightWidth(0)
	copy:setBottomHeight(0)
	copy:setLeftWidth(0)
	return copy
end

function Styles.load()
	local whiteui = Tex.whiteui

	Styles.black = whiteui:tint(0, 0, 0, 1)
	Styles.black9 = whiteui:tint(0, 0, 0, f32(0.9))
	Styles.black8 = whiteui:tint(0, 0, 0, f32(0.8))
	Styles.black6 = whiteui:tint(0, 0, 0, f32(0.6))
	Styles.black5 = whiteui:tint(0, 0, 0, 0.5)
	Styles.black3 = whiteui:tint(0, 0, 0, f32(0.3))
	Styles.none = whiteui:tint(0, 0, 0, 0)
	Styles.grayPanel = whiteui:tint(Pal.darkestGray)
	Styles.grayPanelDark = whiteui:tint(Pal.darkestestGray)
	Styles.flatDown = createFlatDown()
	Styles.flatOver = whiteui:tint(Color.valueOf("454545"))
	Styles.accentDrawable = whiteui:tint(Pal.accent)
	Styles.defaultb = styled(ButtonStyle, {
		down = Tex.buttonDown,
		up = Tex.button,
		over = Tex.buttonOver,
		disabled = Tex.buttonDisabled,
	})
	Styles.underlineb = styled(ButtonStyle, {
		down = Styles.flatOver,
		up = Tex.sideline,
		over = Tex.sidelineOver,
		checked = Styles.flatOver,
	})
	Styles.defaultt = styled(TextButtonStyle, {
		over = Tex.buttonOver,
		disabled = Tex.buttonDisabled,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		down = Tex.buttonDown,
		up = Tex.button,
	})
	Styles.nonet = styled(TextButtonStyle, {
		font = Fonts.outline,
		fontColor = Color.lightGray,
		overFontColor = Pal.accent,
		disabledFontColor = Color.gray,
		up = Styles.none,
	})
	Styles.flatt = styled(TextButtonStyle, {
		over = Styles.flatOver,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		down = Styles.flatOver,
		up = Styles.black,
	})
	Styles.grayt = styled(TextButtonStyle, {
		over = Styles.flatOver,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		disabled = Styles.grayPanelDark,
		down = Styles.flatOver,
		up = Styles.grayPanel,
	})
	Styles.logict = styled(TextButtonStyle, {
		over = Styles.flatOver,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		down = Styles.flatOver,
		up = Tex.underlineWhite,
	})
	Styles.flatBordert = styled(TextButtonStyle, {
		down = Styles.flatOver,
		up = Tex.pane,
		over = Tex.flatDownBase,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
	})
	Styles.cleart = styled(TextButtonStyle, {
		down = Styles.flatDown,
		up = Styles.none,
		over = Styles.flatOver,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
	})
	Styles.flatTogglet = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		checked = Styles.flatDown,
		down = Styles.flatDown,
		up = Styles.black,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.logicTogglet = styled(TextButtonStyle, {
		font = Fonts.outline,
		fontColor = Color.white,
		checked = Styles.accentDrawable,
		down = Styles.accentDrawable,
		up = Styles.black,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.flatToggleMenut = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		checked = Styles.flatDown,
		down = Styles.flatDown,
		up = Tex.clear,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.togglet = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		checked = Tex.buttonDown,
		down = Tex.buttonDown,
		up = Tex.button,
		over = Tex.buttonOver,
		disabled = Tex.buttonDisabled,
		disabledFontColor = Color.gray,
	})
	Styles.clearTogglet = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		down = Styles.flatDown,
		checked = Styles.flatDown,
		up = Styles.black6,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.fullTogglet = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		checked = Styles.flatOver,
		down = Styles.flatOver,
		up = Styles.black,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.squareTogglet = styled(TextButtonStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		checked = Styles.flatOver,
		down = Styles.flatOver,
		up = Tex.pane,
		over = Styles.flatOver,
		disabled = Styles.black,
		disabledFontColor = Color.gray,
	})
	Styles.defaulti = styled(ImageButtonStyle, {
		down = Tex.buttonDown,
		up = Tex.button,
		over = Tex.buttonOver,
		imageDisabledColor = Color.gray,
		imageUpColor = Color.white,
		disabled = Tex.buttonDisabled,
	})
	Styles.nodei = styled(ImageButtonStyle, {
		up = Tex.buttonOver,
		over = Tex.buttonDown,
	})
	Styles.emptyi = styled(ImageButtonStyle, {
		imageDownColor = Pal.accent,
		imageOverColor = Color.lightGray,
		imageUpColor = Color.white,
	})
	Styles.emptyTogglei = styled(ImageButtonStyle, {
		imageCheckedColor = Color.white,
		imageDownColor = Color.white,
		imageUpColor = Color.gray,
		imageDisabledColor = Color.darkGray,
	})
	Styles.selecti = styled(ImageButtonStyle, {
		checked = Tex.buttonSelect,
		up = Styles.none,
	})
	Styles.logici = styled(ImageButtonStyle, {
		imageUpColor = Color.black,
	})
	Styles.geni = styled(ImageButtonStyle, {
		imageDownColor = Pal.accent,
		imageUpColor = Color.black,
	})
	Styles.grayi = styled(ImageButtonStyle, {
		imageUpColor = Color.lightGray,
		imageDownColor = Color.white,
	})
	Styles.graySquarei = styled(ImageButtonStyle, {
		imageUpColor = Color.white,
		imageDownColor = Color.lightGray,
		over = Styles.flatOver,
		down = Styles.flatOver,
		up = Styles.grayPanel,
	})
	Styles.flati = styled(ImageButtonStyle, {
		down = Styles.flatOver,
		up = Styles.black,
		over = Styles.flatOver,
	})
	Styles.squarei = styled(ImageButtonStyle, {
		down = whiteui,
		up = Tex.pane,
		over = Styles.flatDown,
	})
	Styles.clearNonei = styled(ImageButtonStyle, {
		down = Styles.flatDown,
		up = Styles.none,
		over = Styles.flatOver,
		disabled = Styles.none,
		imageDisabledColor = Color.gray,
		imageUpColor = Color.white,
	})
	Styles.squareTogglei = styled(ImageButtonStyle, {
		down = Styles.flatDown,
		checked = Styles.flatDown,
		up = Styles.black,
		over = Styles.flatOver,
	})
	Styles.grayTogglei = styled(ImageButtonStyle, {
		over = Styles.flatOver,
		disabled = Styles.grayPanelDark,
		down = Styles.flatOver,
		up = Styles.grayPanel,
		checked = Styles.flatDown,
	})
	Styles.cleari = styled(ImageButtonStyle, {
		down = Styles.flatDown,
		up = Styles.black6,
		over = Styles.flatOver,
		disabled = Styles.black6,
		imageDisabledColor = Color.lightGray,
		imageUpColor = Color.white,
	})
	Styles.clearTogglei = styled(ImageButtonStyle, {
		down = Styles.flatDown,
		checked = Styles.flatDown,
		up = Styles.black6,
		over = Styles.flatOver,
	})
	Styles.clearNoneTogglei = styled(ImageButtonStyle, {
		down = Styles.flatDown,
		checked = Styles.flatDown,
		up = Styles.none,
		over = Styles.flatOver,
	})
	Styles.defaultPane = styled(ScrollPaneStyle, {
		vScroll = Tex.scroll,
		vScrollKnob = Tex.scrollKnobVerticalBlack,
	})
	Styles.horizontalPane = styled(ScrollPaneStyle, {
		vScroll = Tex.scroll,
		vScrollKnob = Tex.scrollKnobVerticalBlack,
		hScroll = Tex.scrollHorizontal,
		hScrollKnob = Tex.scrollKnobHorizontalBlack,
	})
	Styles.smallPane = styled(ScrollPaneStyle, {
		vScroll = Tex.clear,
		vScrollKnob = Tex.scrollKnobVerticalThin,
	})
	Styles.noBarPane = ScrollPaneStyle.new()
	Styles.defaultSlider = styled(SliderStyle, {
		background = Tex.sliderBack,
		knob = Tex.sliderKnob,
		knobOver = Tex.sliderKnobOver,
		knobDown = Tex.sliderKnobDown,
	})
	Styles.defaultLabel = styled(LabelStyle, {
		font = Fonts.def,
		fontColor = Color.white,
	})
	Styles.outlineLabel = styled(LabelStyle, {
		font = Fonts.outline,
		fontColor = Color.white,
	})
	Styles.techLabel = styled(LabelStyle, {
		font = Fonts.tech,
		fontColor = Color.white,
	})
	Styles.monoLabel = styled(LabelStyle, {
		font = Fonts.monospace,
		fontColor = Color.white,
	})
	Styles.defaultField = styled(TextFieldStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		disabledBackground = Tex.underlineDisabled,
		selection = Tex.selection,
		background = Tex.underline,
		invalidBackground = Tex.underlineRed,
		cursor = Tex.cursor,
		messageFont = Fonts.def,
		messageFontColor = Color.gray,
	})
	Styles.nodeField = styled(TextFieldStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		disabledBackground = Tex.underlineDisabled,
		selection = Tex.selection,
		background = Tex.underlineWhite,
		invalidBackground = Tex.underlineRed,
		cursor = Tex.cursor,
		messageFont = Fonts.def,
		messageFontColor = Color.gray,
	})
	Styles.areaField = styled(TextFieldStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		selection = Tex.selection,
		background = Tex.underline,
		cursor = Tex.cursor,
		messageFont = Fonts.def,
		messageFontColor = Color.gray,
	})
	Styles.nodeArea = styled(TextFieldStyle, {
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
		selection = Tex.selection,
		background = Tex.underlineWhite,
		cursor = Tex.cursor,
		messageFont = Fonts.def,
		messageFontColor = Color.gray,
	})
	Styles.defaultCheck = styled(CheckBoxStyle, {
		checkboxOn = Tex.checkOn,
		checkboxOff = Tex.checkOff,
		checkboxOnOver = Tex.checkOnOver,
		checkboxOver = Tex.checkOver,
		checkboxOnDisabled = Tex.checkOnDisabled,
		checkboxOffDisabled = Tex.checkDisabled,
		font = Fonts.def,
		fontColor = Color.white,
		disabledFontColor = Color.gray,
	})
	Styles.defaultDialog = styled(DialogStyle, {
		stageBackground = Styles.black9,
		titleFont = Fonts.def,
		background = Tex.windowEmpty,
		titleFontColor = Pal.accent,
	})
	Styles.fullDialog = styled(DialogStyle, {
		stageBackground = Styles.black,
		titleFont = Fonts.def,
		background = Tex.windowEmpty,
		titleFontColor = Pal.accent,
	})
	Styles.defaultTree = styled(TreeStyle, {
		plus = Icon.downOpen,
		minus = Icon.upOpen,
		background = Styles.black5,
		over = Styles.flatOver,
	})
end

return Styles
