package;

#if desktop
import Discord.DiscordClient;
#end
import editors.ChartingState;
import flash.text.TextField;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.addons.display.FlxGridOverlay;
import flixel.addons.transition.FlxTransitionableState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.math.FlxMath;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.tweens.FlxTween;
import lime.utils.Assets;
import flixel.system.FlxSound;
import openfl.utils.Assets as OpenFlAssets;
import WeekData;
import flixel.system.FlxAssets.FlxShader;
import openfl.filters.ShaderFilter;
#if MODS_ALLOWED
import sys.FileSystem;
#end

using StringTools;

class FreeplayState extends MusicBeatState
{
	var songs:Array<SongMetadata> = [];

	var selector:FlxText;
	private static var curSelected:Int = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = '';

	var scoreBG:FlxSprite;
	var scoreText:FlxText;
	var diffText:FlxText;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;

	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var curPlaying:Bool = false;

	private var iconArray:Array<HealthIcon> = [];

	var bg:FlxSprite;
	var intendedColor:Int;
	var colorTween:FlxTween;

	public static var category:String = null; // null = the Nightmare / Extras screen
	static var categoryIndex:Int = 0;
	var isChooser:Bool = false; // which screen THIS state is showing
	var labels:Array<Alphabet> = [];
	var arrowLeft:Alphabet;
	var arrowRight:Alphabet;
	var diffNames:Array<String> = [];
	var glitch:GlitchShader;
	var glitchPower:Float = 0;
	var glitchTimer:Float = 1;
	public static var mechDiff:Int = 2; // 0-3, read by the Lua scripts
	var hasMech:Array<Bool> = [];
	var mechBonus:Array<Int> = [];
	var bpms:Array<Int> = [];
	var mechText:FlxText;
	var multText:FlxText;
	var previewTimer:Float = 0;
	var previewBeat:Int = -1;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();
		
		persistentUpdate = true;
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);

		#if desktop
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		WeekData.loadTheFirstEnabledMod();
		if (category == null)
		{
			isChooser = true;
			createChooser();
			super.create();
			return;
		}

		Main.CrashLog.step("freeplay: " + category);
		// name:week:icon:colour:label
		var list:Array<String> = category == 'nightmare' ? [
			"Illusion:1:bf-night:0xFF002338:DISTORTED:false:30:200",
			"Distortion:1:bf-night:0xFF002338:DISTORTED:true:40:170",
			"Vanishing:2:eteled:0xFF2D000C:DELETED:true:10:190",
			"No Traces:2:eteled:0xFF2D000C:DELETED:true:20:185",
			"Fire Corn:3:bambi:0xFF002E09:SPAM:true:10:250",
			"Spamming:3:bambi:0xFF002E09:SPAM:true:20:200",
			"Improbability:4:tricky:0xFF3E0000:MAD:true:10:185",
			"Combat:4:tricky:0xFF3E0000:MAD:true:20:200",
			"Final Nightmare:1:everyone:0xFF000000:NIGHTMARE:true:75:215",
			"Relief:3:gf:0xFFF80074:LOVE:true:0:100"
		] : [
			"Allusion:1:bf-night-b:0xFF9F2C86:DISTORTED:false:30:200",
			"Accusation:3:black:0xFF330F0F:BETRAYAL:true:50:180",
			"Relief (Alt):3:gf:0xFFF80074:LOVE:false:0:100"
		];
		for (line in list)
		{
			var data:Array<String> = line.split(':');
			// 0xFFRRGGBB: read only RRGGBB so it can't overflow on 32-bit phones
			addSong(data[0], 0, data[2], 0xFF000000 | Std.parseInt('0x' + data[3].substr(4)));
			diffNames.push(data[4]);
			hasMech.push(data[5] == 'true');
			mechBonus.push(Std.parseInt(data[6]));
			bpms.push(Std.parseInt(data[7]));
		}

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.globalAntialiasing;
		add(bg);
		bg.screenCenter();

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);

		Main.CrashLog.step("freeplay: background ok");
		if (ClientPrefs.flashing)
		{
			glitch = new GlitchShader();
			FlxG.camera.setFilters([new ShaderFilter(glitch)]);
		}

		for (i in 0...songs.length)
		{
			Main.CrashLog.step("song " + songs[i].songName);
			var songText:Alphabet = new Alphabet(0, (70 * i) + 30, songs[i].songName, true, false);
			songText.isMenuItem = true;
			songText.targetY = i;
			grpSongs.add(songText);

			if (songText.width > 980)
			{
				var textScale:Float = 980 / songText.width;
				songText.scale.x = textScale;
				for (letter in songText.lettersArray)
				{
					letter.x *= textScale;
					letter.offset.x *= textScale;
				}
				//songText.updateHitbox();
				//trace(songs[i].songName + ' new scale: ' + textScale);
			}

			Paths.currentModDirectory = songs[i].folder;
			var icon:HealthIcon = new HealthIcon(songs[i].songCharacter);
			icon.sprTracker = songText;

			// using a FlxGroup is too much fuss!
			iconArray.push(icon);
			add(icon);

			// songText.x += 40;
			// DONT PUT X IN THE FIRST PARAMETER OF new ALPHABET() !!
			// songText.screenCenter(X);
		}
		WeekData.setDirectoryFromWeek();

		scoreText = new FlxText(FlxG.width * 0.7, 5, 0, "", 32);
		scoreText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);

		scoreBG = new FlxSprite(scoreText.x - 6, 0).makeGraphic(1, 66, 0xFF000000);
		scoreBG.alpha = 0.6;
		add(scoreBG);

		diffText = new FlxText(scoreText.x, scoreText.y + 36, 0, "", 24);
		diffText.font = scoreText.font;
		add(diffText);

		add(scoreText);

		// Mechanics Difficulty box, under the score
		var boxX:Float = FlxG.width - 540;
		var box:FlxSprite = new FlxSprite(boxX, 90).makeGraphic(540, 90, 0xFF000000);
		box.alpha = 0.6;
		add(box);
		var mechTitle:FlxText = new FlxText(boxX + 10, 100, 0, 'MECHANICS DIFFICULTY:', 28);
		mechTitle.setFormat(Paths.font('vcr.ttf'), 28, FlxColor.WHITE);
		add(mechTitle);
		mechText = new FlxText(boxX + 10, 140, 0, '', 28);
		mechText.setFormat(Paths.font('vcr.ttf'), 28, 0xFFFF0099);
		add(mechText);
		multText = new FlxText(boxX + 250, 140, 280, '', 28);
		multText.setFormat(Paths.font('vcr.ttf'), 28, FlxColor.WHITE, RIGHT);
		add(multText);

		Main.CrashLog.step("freeplay: list built");
		if(curSelected >= songs.length) curSelected = 0;
		bg.color = songs[curSelected].color;
		intendedColor = bg.color;

		if(lastDifficultyName == '')
		{
			lastDifficultyName = CoolUtil.defaultDifficulty;
		}
		curDifficulty = Math.round(Math.max(0, CoolUtil.defaultDifficulties.indexOf(lastDifficultyName)));
		
		changeSelection();
		changeDiff();

		var swag:Alphabet = new Alphabet(1, 0, "swag");

		// JUST DOIN THIS SHIT FOR TESTING!!!
		/* 
			var md:String = Markdown.markdownToHtml(Assets.getText('CHANGELOG.md'));

			var texFel:TextField = new TextField();
			texFel.width = FlxG.width;
			texFel.height = FlxG.height;
			// texFel.
			texFel.htmlText = md;

			FlxG.stage.addChild(texFel);

			// scoreText.textField.htmlText = md;

			trace(md);
		 */

		var textBG:FlxSprite = new FlxSprite(0, FlxG.height - 26).makeGraphic(FlxG.width, 26, 0xFF000000);
		textBG.alpha = 0.6;
		add(textBG);

		#if PRELOAD_ALL
		var leText:String = "Press X to listen to the Song / Press C to open the Gameplay Changers Menu / Press Y to Reset your Score and Accuracy.";
		var size:Int = 16;
		#else
		var leText:String = "Press C to open the Gameplay Changers Menu / Press Y to Reset your Score and Accuracy.";
		var size:Int = 18;
		#end
		var text:FlxText = new FlxText(textBG.x, textBG.y + 4, FlxG.width, leText, size);
		text.setFormat(Paths.font("vcr.ttf"), size, FlxColor.WHITE, RIGHT);
		text.scrollFactor.set();
		add(text);

                #if android
                Main.CrashLog.step("freeplay: buttons");
                addVirtualPad(FULL, A_B_C_X_Y);
                #end

		super.create();
		Main.CrashLog.step("freeplay: ready");
	}

	function createChooser()
	{
		var back:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		back.color = 0xFF33009A;
		back.antialiasing = ClientPrefs.globalAntialiasing;
		back.screenCenter();
		add(back);

		var names:Array<String> = ['Nightmare', 'Extras'];
		for (i in 0...names.length)
		{
			var label:Alphabet = new Alphabet(0, 0, names[i], true, false);
			label.screenCenter();
			label.y += i * 90 - 45;
			labels.push(label);
			add(label);
		}
		arrowLeft = new Alphabet(0, 0, '>', true, false);
		arrowRight = new Alphabet(0, 0, '<', true, false);
		add(arrowLeft);
		add(arrowRight);
		changeCategory(0);

		#if android
		addVirtualPad(UP_DOWN, A_B);
		#end
	}

	function changeCategory(change:Int)
	{
		categoryIndex = (categoryIndex + change + 2) % 2;
		for (i in 0...labels.length) labels[i].alpha = i == categoryIndex ? 1 : 0.6;
		var label:Alphabet = labels[categoryIndex];
		arrowLeft.x = label.x - 63;
		arrowRight.x = label.x + label.width + 15;
		arrowLeft.y = arrowRight.y = label.y;
	}

	function updateChooser(elapsed:Float)
	{
		if (controls.UI_UP_P || controls.UI_DOWN_P)
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			changeCategory(1);
		}
		if (controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			persistentUpdate = false;
			MusicBeatState.switchState(new MainMenuState());
		}
		else if (controls.ACCEPT)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'));
			category = categoryIndex == 0 ? 'nightmare' : 'extras';
			curSelected = 0;
			persistentUpdate = false;
			MusicBeatState.switchState(new FreeplayState());
		}
		super.update(elapsed);
	}

	// the later songs glitch harder, like on PC
	function songGlitch():Float
	{
		return switch (songs[curSelected].songName.toLowerCase())
		{
			case 'vanishing' | 'no traces': 0.6;
			case 'fire corn' | 'spamming': 0.7;
			case 'improbability' | 'combat': 0.7;
			case 'final nightmare': 1;
			case 'allusion' | 'accusation': 0.6;
			default: 0;
		}
	}

	function updateGlitch(elapsed:Float)
	{
		// the screen bumps on each beat of the song that's playing
		if (instPlaying == curSelected && FlxG.sound.music != null)
		{
			var beat:Int = Math.floor(FlxG.sound.music.time / (60000 / bpms[curSelected]));
			if (beat != previewBeat)
			{
				previewBeat = beat;
				if (ClientPrefs.camZooms) FlxG.camera.zoom = 1.025;
				if (songGlitch() > 0 && beat % 2 == 0) glitchPower = songGlitch();
			}
		}
		FlxG.camera.zoom = FlxMath.lerp(1, FlxG.camera.zoom, Math.max(0, 1 - elapsed * 7));

		if (glitch == null) return;
		glitchTimer -= elapsed;
		if (glitchTimer <= 0)
		{
			glitchTimer = FlxG.random.float(0.3, 1.2);
			glitchPower = songGlitch();
			if (glitchPower >= 1) FlxG.camera.shake(0.004, 0.15);
		}
		glitchPower = Math.max(0, glitchPower - elapsed * 2);
		glitch.amount.value = [glitchPower * FlxG.random.float(0.006, 0.022)];
	}

	function changeMech(change:Int)
	{
		mechDiff = (mechDiff + change + 4) % 4;
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		updateMech();
	}

	public static function mechName():String
	{
		return ['NONE', 'EASY', 'STANDARD', 'HARD'][mechDiff];
	}

	function updateMech()
	{
		if (mechText == null) return;
		mechText.text = '< ' + mechName() + ' >';
		var bonus:Float = hasMech[curSelected] ? mechBonus[curSelected] / 100 * [0, 0.5, 1, 1.5][mechDiff] : 0;
		multText.text = 'MULTIPLIER: ' + FlxMath.roundDecimal(1 + bonus, 2) + 'x';
	}

	override function closeSubState() {
		if (!isChooser) changeSelection(0, false);
		persistentUpdate = true;
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int)
	{
		songs.push(new SongMetadata(songName, weekNum, songCharacter, color));
	}

	function weekIsLocked(name:String):Bool {
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0 && (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	/*public function addWeek(songs:Array<String>, weekNum:Int, weekColor:Int, ?songCharacters:Array<String>)
	{
		if (songCharacters == null)
			songCharacters = ['bf'];

		var num:Int = 0;
		for (song in songs)
		{
			addSong(song, weekNum, songCharacters[num]);
			this.songs[this.songs.length-1].color = weekColor;

			if (songCharacters.length != 1)
				num++;
		}
	}*/

	var instPlaying:Int = -1;
	private static var vocals:FlxSound = null;
	var holdTime:Float = 0;
	override function update(elapsed:Float)
	{
		if (FlxG.sound.music.volume < 0.7)
		{
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;
		}

		if (isChooser)
		{
			updateChooser(elapsed);
			return;
		}
		updateGlitch(elapsed);


		lerpScore = Math.floor(FlxMath.lerp(lerpScore, intendedScore, CoolUtil.boundTo(elapsed * 24, 0, 1)));
		lerpRating = FlxMath.lerp(lerpRating, intendedRating, CoolUtil.boundTo(elapsed * 12, 0, 1));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		var ratingSplit:Array<String> = Std.string(Highscore.floorDecimal(lerpRating * 100, 2)).split('.');
		if(ratingSplit.length < 2) { //No decimals, add an empty space
			ratingSplit.push('');
		}
		
		while(ratingSplit[1].length < 2) { //Less than 2 decimals in it, add decimals then
			ratingSplit[1] += '0';
		}

		scoreText.text = 'PERSONAL BEST: ' + lerpScore + ' (' + ratingSplit.join('.') + '%)';
		positionHighscore();

		var upP = controls.UI_UP_P;
		var downP = controls.UI_DOWN_P;
		var accepted = controls.ACCEPT;
		var autoPreview:Bool = false;
		if (previewTimer > 0)
		{
			previewTimer -= elapsed;
			autoPreview = previewTimer <= 0;
		}
		var space = autoPreview || FlxG.keys.justPressed.SPACE #if android || _virtualpad.buttonX.justPressed #end;
		var ctrl = FlxG.keys.justPressed.CONTROL #if android || _virtualpad.buttonC.justPressed #end;

		var shiftMult:Int = 1;
		if(FlxG.keys.pressed.SHIFT) shiftMult = 3;

		if(songs.length > 1)
		{
			if (upP)
			{
				changeSelection(-shiftMult);
				holdTime = 0;
			}
			if (downP)
			{
				changeSelection(shiftMult);
				holdTime = 0;
			}

			if(controls.UI_DOWN || controls.UI_UP)
			{
				var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
				holdTime += elapsed;
				var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

				if(holdTime > 0.5 && checkNewHold - checkLastHold > 0)
				{
					changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
					changeDiff();
				}
			}
		}

		if (controls.UI_LEFT_P)
			changeMech(-1);
		else if (controls.UI_RIGHT_P)
			changeMech(1);
		else if (upP || downP) changeDiff();

		if (controls.BACK)
		{
			persistentUpdate = false;
			if(colorTween != null) {
				colorTween.cancel();
			}
			FlxG.sound.play(Paths.sound('cancelMenu'));
			category = null;
			destroyFreeplayVocals();
			instPlaying = -1;
			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.7);
			MusicBeatState.switchState(new FreeplayState());
		}

		if(ctrl)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubstate());
		}
		else if(space)
		{
			if(instPlaying != curSelected)
			{
				#if PRELOAD_ALL
				destroyFreeplayVocals();
				FlxG.sound.music.volume = 0;
				Paths.currentModDirectory = songs[curSelected].folder;
				var poop:String = Highscore.formatSong(songs[curSelected].songName.toLowerCase(), curDifficulty);
				PlayState.SONG = Song.loadFromJson(poop, songs[curSelected].songName.toLowerCase());
				if (PlayState.SONG.needsVoices)
					vocals = new FlxSound().loadEmbedded(Paths.voices(PlayState.SONG.song));
				else
					vocals = new FlxSound();

				FlxG.sound.list.add(vocals);
				FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.7);
				vocals.play();
				vocals.persist = true;
				vocals.looped = true;
				vocals.volume = 0.7;
				instPlaying = curSelected;
				Conductor.changeBPM(bpms[curSelected]);
				previewBeat = -1;
				#end
			}
		}

		else if (accepted)
		{
			persistentUpdate = false;
			var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
			var poop:String = Highscore.formatSong(songLowercase, curDifficulty);
			/*#if MODS_ALLOWED
			if(!sys.FileSystem.exists(Paths.modsJson(songLowercase + '/' + poop)) && !sys.FileSystem.exists(Paths.json(songLowercase + '/' + poop))) {
			#else
			if(!OpenFlAssets.exists(Paths.json(songLowercase + '/' + poop))) {
			#end
				poop = songLowercase;
				curDifficulty = 1;
				trace('Couldnt find file');
			}*/
			trace(poop);

			PlayState.SONG = Song.loadFromJson(poop, songLowercase);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;

			trace('CURRENT WEEK: ' + WeekData.getWeekFileName());
			if(colorTween != null) {
				colorTween.cancel();
			}
			
			if (FlxG.keys.pressed.SHIFT){
				LoadingState.loadAndSwitchState(new ChartingState());
			}else{
				persistentUpdate = false;
				MusicBeatState.switchState(new SkinSelectState());
			}

			FlxG.sound.music.volume = 0;
					
			destroyFreeplayVocals();
		}
		else if(controls.RESET #if android || _virtualpad.buttonY.justPressed #end)
		{
			persistentUpdate = false;
			openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter));
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}
		super.update(elapsed);
	}

	public static function destroyFreeplayVocals() {
		if(vocals != null) {
			vocals.stop();
			vocals.destroy();
		}
		vocals = null;
	}

	function changeDiff(change:Int = 0)
	{
		curDifficulty += change;

		if (curDifficulty < 0)
			curDifficulty = CoolUtil.difficulties.length-1;
		if (curDifficulty >= CoolUtil.difficulties.length)
			curDifficulty = 0;
		if (diffNames.length == 0) return;

		lastDifficultyName = CoolUtil.difficulties[curDifficulty];

		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		#end

		PlayState.storyDifficulty = curDifficulty;
		diffText.text = '< ' + diffNames[curSelected] + ' >';
		diffText.color = 0xFFFF2020;
		positionHighscore();
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curSelected += change;

		if (curSelected < 0)
			curSelected = songs.length - 1;
		if (curSelected >= songs.length)
			curSelected = 0;
			
		var newColor:Int = songs[curSelected].color;
		if(newColor != intendedColor) {
			if(colorTween != null) {
				colorTween.cancel();
			}
			intendedColor = newColor;
			colorTween = FlxTween.color(bg, 1, bg.color, intendedColor, {
				onComplete: function(twn:FlxTween) {
					colorTween = null;
				}
			});
		}

		// selector.y = (70 * curSelected) + 30;

		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		#end

		var bullShit:Int = 0;

		for (i in 0...iconArray.length)
		{
			iconArray[i].alpha = 0.6;
		}

		iconArray[curSelected].alpha = 1;

		for (item in grpSongs.members)
		{
			item.targetY = bullShit - curSelected;
			bullShit++;

			item.alpha = 0.6;
			// item.setGraphicSize(Std.int(item.width * 0.8));

			if (item.targetY == 0)
			{
				item.alpha = 1;
				// item.setGraphicSize(Std.int(item.width));
			}
		}
		
		Paths.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;

		CoolUtil.difficulties = ['Normal'];
		glitchPower = Math.max(0.4, songGlitch());
		curDifficulty = 0;
		if (diffText != null) changeDiff();
		previewTimer = 0.6;
		updateMech();
	}

	private function positionHighscore() {
		scoreText.x = FlxG.width - scoreText.width - 6;

		scoreBG.scale.x = FlxG.width - scoreText.x + 6;
		scoreBG.x = FlxG.width - (scoreBG.scale.x / 2);
		diffText.x = Std.int(scoreBG.x + (scoreBG.width / 2));
		diffText.x -= diffText.width / 2;
	}
}

class GlitchShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header
		uniform float amount;
		void main()
		{
			vec2 uv = openfl_TextureCoordv;
			vec4 mid = texture2D(bitmap, uv);
			float r = texture2D(bitmap, uv + vec2(amount, 0.0)).r;
			float b = texture2D(bitmap, uv - vec2(amount, 0.0)).b;
			gl_FragColor = vec4(r, mid.g, b, mid.a);
		}
	')
	public function new()
	{
		super();
		amount.value = [0.0];
	}
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var songCharacter:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Paths.currentModDirectory;
		if(this.folder == null) this.folder = '';
	}
}
