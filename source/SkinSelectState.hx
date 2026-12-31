package;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.display.BitmapData;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import sys.io.File;

using StringTools;

typedef Preview = {image:BitmapData, width:Int, height:Int, count:Int, feet:Int};

// The mod's Skin Selector: shown after picking a song in Freeplay
class SkinSelectState extends MusicBeatState
{
	public static var skin:String = 'ic'; // read by the Lua scripts
	static var selected:Int = 0;
	static var previews:Map<String, Preview> = new Map();
	static inline var SIZE:Float = 0.65; // how big the PC mod draws them
	static inline var FLOOR:Float = 560; // every skin's feet stand on this line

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
		write(618, 'Song: ' + PlayState.SONG.song + ' (Mechanics: ' + FreeplayState.mechName() + ')', 20, LEFT);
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

	// only the idle frames are kept: the full sheets are too big to hold several on a phone
	function preview(name:String):Preview
	{
		if (previews.exists(name)) return previews.get(name);

		var root:String = SUtil.getPath() + 'mods/';
		var json:Dynamic = haxe.Json.parse(clean(File.getContent(root + 'characters/' + name + '.json')));
		var prefix:String = 'BF idle dance';
		var anims:Array<Dynamic> = json.animations;
		for (a in anims)
			if (a.anim == 'idle') prefix = a.name;

		var sheetPath:String = root + 'images/' + json.image;
		var frames:Array<Xml> = [];
		for (node in Xml.parse(clean(File.getContent(sheetPath + '.xml'))).firstElement().elements())
			if (node.get('name').startsWith(prefix)) frames.push(node);

		var cellW:Int = 1;
		var cellH:Int = 1;
		for (f in frames)
		{
			cellW = Std.int(Math.max(cellW, Math.ceil(number(f, 'frameWidth', number(f, 'width', 0)) * SIZE)));
			cellH = Std.int(Math.max(cellH, Math.ceil(number(f, 'frameHeight', number(f, 'height', 0)) * SIZE)));
		}

		// lay the frames out in a small grid
		var columns:Int = Std.int(Math.max(1, Math.floor(4096 / cellW)));
		var sheet:BitmapData = BitmapData.fromFile(sheetPath + '.png');
		var out:BitmapData = new BitmapData(cellW * columns, cellH * Math.ceil(frames.length / columns), true, 0);
		for (i in 0...frames.length)
		{
			var f:Xml = frames[i];
			var w:Int = number(f, 'width', 0);
			var h:Int = number(f, 'height', 0);
			var piece:BitmapData = new BitmapData(w, h, true, 0);
			piece.copyPixels(sheet, new Rectangle(number(f, 'x', 0), number(f, 'y', 0), w, h), new Point());
			var place:Matrix = new Matrix(SIZE, 0, 0, SIZE,
				(i % columns) * cellW - number(f, 'frameX', 0) * SIZE,
				Std.int(i / columns) * cellH - number(f, 'frameY', 0) * SIZE);
			out.draw(piece, place, null, null, null, true);
			piece.dispose();
		}
		sheet.dispose();

		// lowest visible pixel of the first frame = where the feet are
		var first:BitmapData = new BitmapData(cellW, cellH, true, 0);
		first.copyPixels(out, new Rectangle(0, 0, cellW, cellH), new Point());
		var seen:Rectangle = first.getColorBoundsRect(0xFF000000, 0x00000000, false);
		first.dispose();

		var result:Preview = {image: out, width: cellW, height: cellH, count: frames.length, feet: Std.int(seen.y + seen.height)};
		previews.set(name, result);
		return result;
	}

	static function number(node:Xml, key:String, fallback:Int):Int
	{
		var value:String = node.get(key);
		return value == null ? fallback : Std.parseInt(value);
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
			var p:Preview = preview(name);
			spr.loadGraphic(p.image, true, p.width, p.height, true); // a copy, so the cache survives
			spr.animation.add('idle', [for (n in 0...p.count) n], 24, true);
			spr.animation.play('idle');
			spr.updateHitbox();
			spr.flipX = true;
			spr.x = FlxG.width / 2 + (i - 1) * 470 - spr.width / 2;
			spr.y = FLOOR - p.feet;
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
