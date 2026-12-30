package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import sys.io.File;

using StringTools;

// The mod's Skin Selector: shown after picking a song in Freeplay
class SkinSelectState extends MusicBeatState
{
	public static var skin:String = 'ic'; // read by the Lua scripts
	static var selected:Int = 0;
	static var previews:Map<String, BitmapData> = new Map();

	// character file, name shown, background colour
	static var skins:Array<Array<Dynamic>> = [
		['boyfriend', 'Indie Cross BF', 0xFF14202E],
		['skin-b3-bf', 'Nightmare B3 BF', 0xFF2A2414],
		['skin-bsides-bf', 'Nightmare B-Sides BF', 0xFF22142E],
		['skin-dsides-bf', 'Nightmare D-Sides BF', 0xFF2E1424],
		['skin-female-bf', 'Nightmare Female BF', 0xFF140F2E],
		['skin-ghost-bf', 'Nightmare Ghost BF', 0xFF10262E],
		['skin-mc-bf', 'Nightmare MC BF', 0xFF1C2418],
		['skin-minus-blue-bf', 'Nightmare Minus BF (Blue)', 0xFF102A2C],
		['skin-minus-green-bf', 'Nightmare Minus BF (Green)', 0xFF122A14],
		['skin-minus-red-bf', 'Nightmare Minus BF (Red)', 0xFF2A1212],
		['skin-neon-bf', 'Nightmare Neon BF', 0xFF16300F],
		['skin-sneeple-bf', 'Nightmare Sneeple BF', 0xFF182A14],
		['skin-soft-bf', 'Nightmare Soft BF', 0xFF10282A],
		['skin-sunk-bf', 'Nightmare Sunk BF', 0xFF12182E],
		['skin-zombie-bf', 'Nightmare Zombie BF', 0xFF30100F]
	];

	var band:FlxSprite;
	var nameText:FlxText;
	var shown:Array<FlxSprite> = [];
	var leaving:Bool = false;

	override function create()
	{
		Main.CrashLog.step("skin selector");
		FlxG.camera.bgColor = FlxColor.BLACK;

		band = new FlxSprite(0, 120).makeGraphic(FlxG.width, 480, FlxColor.WHITE);
		add(band);

		for (i in 0...3)
		{
			var spr:FlxSprite = new FlxSprite();
			spr.antialiasing = ClientPrefs.globalAntialiasing;
			shown.push(spr);
			add(spr);
		}

		add(new FlxSprite(0, 114).makeGraphic(FlxG.width, 6, FlxColor.WHITE));
		add(new FlxSprite(0, 600).makeGraphic(FlxG.width, 6, FlxColor.WHITE));
		write(10, 'SKIN SELECTOR', 62, CENTER);
		nameText = write(80, '', 28, CENTER);
		write(618, 'Song: ' + PlayState.SONG.song + ' (Mechanics: STANDARD)', 20, LEFT);
		write(662, 'LEFT / RIGHT - Change Between Skins\nACCEPT - Select Skin and Start', 18, LEFT);

		change(0);

		#if android
		addVirtualPad(FULL, A_B);
		#end
		super.create();
	}

	function write(y:Float, text:String, size:Int, align:FlxTextAlign):FlxText
	{
		var t:FlxText = new FlxText(20, y, FlxG.width - 40, text, size);
		t.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, align);
		add(t);
		return t;
	}

	// only one frame is kept: the full sheets are too big to hold several on a phone
	function preview(name:String):BitmapData
	{
		if (previews.exists(name)) return previews.get(name);

		var root:String = SUtil.getPath() + 'mods/';
		var json:Dynamic = haxe.Json.parse(clean(File.getContent(root + 'characters/' + name + '.json')));
		var prefix:String = 'BF idle dance';
		var anims:Array<Dynamic> = json.animations;
		for (a in anims)
			if (a.anim == 'idle') prefix = a.name;

		var sheetPath:String = root + 'images/' + json.image;
		var frame:Xml = null;
		for (node in Xml.parse(clean(File.getContent(sheetPath + '.xml'))).firstElement().elements())
		{
			if (node.get('name').startsWith(prefix))
			{
				frame = node;
				break;
			}
		}

		var sheet:BitmapData = BitmapData.fromFile(sheetPath + '.png');
		var w:Int = Std.parseInt(frame.get('width'));
		var h:Int = Std.parseInt(frame.get('height'));
		var out:BitmapData = new BitmapData(w, h, true, 0);
		out.copyPixels(sheet, new Rectangle(Std.parseInt(frame.get('x')), Std.parseInt(frame.get('y')), w, h), new Point());
		sheet.dispose();
		previews.set(name, out);
		return out;
	}

	static function clean(text:String):String
	{
		if (text.charCodeAt(0) == 0xFEFF) text = text.substr(1);
		return text.substr(0, Std.int(Math.max(text.lastIndexOf('}'), text.lastIndexOf('>')) + 1));
	}

	function change(by:Int)
	{
		selected = (selected + by + skins.length) % skins.length;
		var info:Array<Dynamic> = skins[selected];
		band.color = info[2];
		nameText.text = '< ' + info[1] + ' >';

		// previous (dim), chosen (middle), next (dim)
		for (i in 0...3)
		{
			var name:String = skins[(selected + i - 1 + skins.length) % skins.length][0];
			var spr:FlxSprite = shown[i];
			Main.CrashLog.step("skin preview " + name);
			spr.loadGraphic(preview(name), false, 0, 0, true); // a copy, so the cache survives
			spr.setGraphicSize(0, i == 1 ? 340 : 260);
			spr.updateHitbox();
			spr.flipX = true;
			spr.x = FlxG.width / 2 + (i - 1) * 470 - spr.width / 2;
			spr.y = 360 - spr.height / 2;
			spr.alpha = i == 1 ? 1 : 0.25;
		}
	}

	override function update(elapsed:Float)
	{
		if (!leaving)
		{
			if (controls.UI_LEFT_P || controls.UI_RIGHT_P)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
				change(controls.UI_LEFT_P ? -1 : 1);
			}
			if (controls.BACK)
			{
				leaving = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new FreeplayState());
			}
			else if (controls.ACCEPT)
			{
				leaving = true;
				var name:String = skins[selected][0];
				skin = name == 'boyfriend' ? 'ic' : name;
				Main.CrashLog.step("start song with skin " + skin);
				FlxG.sound.play(Paths.sound('confirmMenu'));
				LoadingState.loadAndSwitchState(new PlayState());
			}
		}
		super.update(elapsed);
	}
}
