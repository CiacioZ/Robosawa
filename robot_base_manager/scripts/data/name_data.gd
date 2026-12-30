# name_data.gd - Nomi di persone e Robot, da estrarre a caso (2026-12-30)
# Il personale arriva da tutto il mondo: ogni gruppo ha i suoi nomi da uomo, da donna e i suoi
# cognomi, e "region" è la regione della mappa da cui viene (chi è di casa si presenta più spesso).
# Un asterisco dopo il cognome: al femminile prende una «a» (Volkov, Volkova).
# Solo lettere che i caratteri del gioco sanno scrivere (quelle dell'Europa occidentale).
# Li estrae NameMaker. Per aggiungere nomi basta allungare gli elenchi.
class_name NameData
extends RefCounted

const PEOPLE := [
	{ "region": "giappone", "weight": 3.0,
		"m": ["Koji", "Tetsuya", "Shiro", "Ryoma", "Hayato", "Musashi", "Akira", "Daijiro", "Shinji", "Kenta", "Takeshi", "Hiroshi",
			"Satoru", "Goro", "Noboru", "Makoto", "Daisuke", "Ren", "Sota", "Tsubasa", "Isamu", "Kenji", "Masaru", "Naoki", "Ryu", "Seiji",
			"Taro", "Yosuke", "Kira", "Jiro", "Tadashi", "Hideki"],
		"f": ["Sayaka", "Jun", "Michi", "Hikaru", "Asuka", "Rei", "Misato", "Naoko", "Keiko", "Aya", "Emi", "Haruka", "Kaori", "Mariko",
			"Midori", "Nanami", "Reiko", "Sakura", "Tomoko", "Chiyo", "Fumiko", "Hana", "Junko", "Kiyomi", "Mio", "Noriko", "Rina",
			"Satsuki", "Yuki", "Kasumi", "Izumi", "Tomoe"],
		"s": ["Tanaka", "Sato", "Takahashi", "Watanabe", "Ito", "Yamamoto", "Nakamura", "Kobayashi", "Kato", "Yoshida", "Yamada",
			"Sasaki", "Yamaguchi", "Matsumoto", "Inoue", "Kimura", "Hayashi", "Shimizu", "Mori", "Ikeda", "Hashimoto", "Ishikawa",
			"Ogawa", "Okada", "Hasegawa", "Fujita", "Arai", "Kaneko", "Nishimura", "Sakamoto", "Aoki", "Kuroda", "Maeda", "Uchida",
			"Morita", "Hoshino"] },
	{ "region": "europa", "weight": 1.6,      # Italia
		"m": ["Marco", "Luca", "Matteo", "Davide", "Stefano", "Giorgio", "Fabio", "Bruno", "Sergio", "Nicola", "Tommaso", "Elio",
			"Renzo", "Ettore", "Flavio", "Corrado", "Dino", "Ivo", "Saverio", "Tullio"],
		"f": ["Giulia", "Chiara", "Francesca", "Elena", "Silvia", "Marta", "Alessia", "Paola", "Irene", "Viola", "Ada", "Livia", "Bianca",
			"Teresa", "Ilaria", "Caterina", "Serena", "Nora", "Ornella", "Agata"],
		"s": ["Rossi", "Ferri", "Bianchi", "Russo", "Romano", "Colombo", "Ricci", "Marino", "Greco", "Gallo", "Conti", "De Luca", "Costa",
			"Giordano", "Rizzo", "Lombardi", "Barbieri", "Santoro", "Mariani", "Rinaldi", "Ferrara", "Longo", "Serra", "Vitale", "Bassi",
			"Pellegrini", "Sartori", "Valenti", "Donati", "Monti"] },
	{ "region": "europa", "weight": 0.8,      # Francia
		"m": ["Luc", "Antoine", "Julien", "Mathieu", "Bastien", "Rémi", "Olivier", "Thierry", "Gilles", "Lucien", "Fabrice", "Benoît",
			"Cédric", "Loïc"],
		"f": ["Élodie", "Manon", "Claire", "Sylvie", "Margot", "Juliette", "Odile", "Amélie", "Colette", "Noémie", "Solène", "Aurélie",
			"Hélène", "Kamille"],
		"s": ["Bernard", "Dubois", "Moreau", "Lefebvre", "Garnier", "Fournier", "Lambert", "Girard", "Mercier", "Blanchard", "Chevalier",
			"Marchand", "Leroy", "Faure", "Perrin", "Morel", "Gauthier", "Roussel", "Besson", "Colin"] },
	{ "region": "europa", "weight": 0.8,      # Germania e Austria
		"m": ["Lukas", "Felix", "Jonas", "Dieter", "Jürgen", "Stefan", "Uwe", "Matthias", "Florian", "Emil", "Rainer", "Torsten", "Moritz",
			"Holger"],
		"f": ["Greta", "Lena", "Heike", "Anke", "Katrin", "Johanna", "Frieda", "Sabine", "Petra", "Liesel", "Birgit", "Renate", "Annika",
			"Gudrun"],
		"s": ["Müller", "Schmidt", "Weber", "Wagner", "Becker", "Hoffmann", "Schäfer", "Koch", "Bauer", "Richter", "Klein", "Neumann",
			"Schwarz", "Krüger", "Hartmann", "Lange", "Vogel", "Keller", "Brandt", "Lindner"] },
	{ "region": "europa", "weight": 0.7,      # Nord
		"m": ["Lars", "Erik", "Nils", "Magnus", "Anders", "Björn", "Sven", "Mikko", "Jari", "Eero", "Søren", "Håkon", "Leif", "Torben"],
		"f": ["Astrid", "Ingrid", "Freja", "Solveig", "Linnea", "Sigrid", "Aino", "Kaisa", "Maja", "Tuuli", "Ronja", "Signe", "Helmi", "Tove"],
		"s": ["Lindqvist", "Johansson", "Bergström", "Nilsen", "Hansen", "Andersen", "Dahl", "Virtanen", "Korhonen", "Nieminen",
			"Sørensen", "Holm", "Sandberg", "Ekström", "Lund", "Haugen", "Falk", "Nyberg", "Laine", "Strand"] },
	{ "region": "europa", "weight": 0.8,      # Est
		"m": ["Ivan", "Dmitri", "Oleg", "Anatoli", "Maxim", "Pavel", "Konstantin", "Taras", "Piotr", "Marek", "Kamil", "Goran", "Zoran",
			"Dragan", "Nikola", "Tibor"],
		"f": ["Natasha", "Olga", "Irina", "Svetlana", "Ludmila", "Vera", "Tatiana", "Oksana", "Polina", "Halina", "Dorota", "Kinga",
			"Milena", "Jelena", "Vesna", "Ilona"],
		"s": ["Volkov*", "Sokolov*", "Morozov*", "Orlov*", "Smirnov*", "Lebedev*", "Kuznetsov*", "Kovalenko", "Bondarenko", "Tkachenko",
			"Kravchenko", "Melnik", "Savchuk", "Nowak", "Mazur", "Krawczyk", "Wrona", "Sikora", "Dudek", "Horvat", "Novak", "Szabo",
			"Farkas", "Molnar"] },
	{ "region": "europa", "weight": 0.7,      # Isole britanniche
		"m": ["Angus", "Owen", "Desmond", "Rhys", "Alistair", "Callum", "Rupert", "Nigel", "Declan", "Ewan"],
		"f": ["Fiona", "Maeve", "Harriet", "Rosalind", "Tessa", "Moira", "Imogen", "Bronwen", "Deirdre", "Poppy"],
		"s": ["Hughes", "Doyle", "MacLeod", "Fletcher", "Whitaker", "Byrne", "Gallagher", "Pritchard", "Sinclair", "Ashworth", "Barlow",
			"Kendrick", "Lockhart", "Maddox", "Penrose", "Redfern"] },
	{ "region": "nord_america", "weight": 1.6,
		"m": ["Jack", "Wesley", "Dylan", "Curtis", "Marcus", "Nathan", "Calvin", "Russell", "Trevor", "Harvey", "Elliot", "Travis", "Wyatt",
			"Clayton", "Reggie", "Hank", "Dustin", "Leroy"],
		"f": ["Grace", "Daisy", "Megan", "Ruby", "Abigail", "Hazel", "Josephine", "Savannah", "Peggy", "Loretta", "Dakota", "Brooke", "June",
			"Sheila", "Tiffany", "Wendy", "Darlene", "Faith"],
		"s": ["Carter", "Bennett", "Walker", "Foster", "Reed", "Sullivan", "Murphy", "Parker", "Collins", "Brooks", "Hayes", "Marshall",
			"Thompson", "Whitfield", "Calloway", "Hutchins", "Pruitt", "Redhawk", "Tremblay", "Lavoie", "Boudreaux", "Grady", "Dawson",
			"McCoy"] },
	{ "region": "sud_america", "weight": 1.6,      # di lingua spagnola
		"m": ["Diego", "Javier", "Mateo", "Andrés", "Santiago", "Emilio", "Joaquín", "Hernán", "Ramiro", "Tomás", "Esteban", "Ignacio",
			"Álvaro", "Facundo", "Lautaro", "Nahuel"],
		"f": ["Lucía", "Valentina", "Camila", "Ximena", "Paloma", "Inés", "Rocío", "Marisol", "Esperanza", "Renata", "Catalina", "Pilar",
			"Consuelo", "Soledad", "Ayelén", "Mercedes"],
		"s": ["García", "Fernández", "López", "Martínez", "Sánchez", "Ramírez", "Flores", "Vargas", "Castillo", "Ortega", "Rojas", "Mendoza",
			"Navarro", "Salazar", "Cabrera", "Herrera", "Molina", "Quispe", "Peralta", "Aguilar", "Ibarra", "Montoya", "Zapata", "Mamani"] },
	{ "region": "sud_america", "weight": 1.0,      # di lingua portoghese
		"m": ["João", "Caio", "Vinícius", "Davi", "Otávio", "Rui", "Nuno", "Duarte", "Murilo", "Jorge", "Edson", "Raul"],
		"f": ["Beatriz", "Larissa", "Iracema", "Joana", "Leonor", "Mariana", "Taís", "Júlia", "Débora", "Fernanda", "Jandira", "Yara"],
		"s": ["Silva", "Souza", "Oliveira", "Pereira", "Almeida", "Carvalho", "Ribeiro", "Barbosa", "Moreira", "Teixeira", "Cardoso",
			"Nascimento", "Fonseca", "Azevedo", "Tavares", "Queiroz"] },
	{ "region": "africa", "weight": 1.8,
		"m": ["Kwame", "Kofi", "Chinedu", "Emeka", "Tunde", "Sipho", "Themba", "Moussa", "Ousmane", "Juma", "Baraka", "Tesfaye", "Dawit",
			"Sekou", "Jabari", "Lamine"],
		"f": ["Amina", "Ngozi", "Adaeze", "Zanele", "Thandiwe", "Aminata", "Mariama", "Wanjiru", "Akinyi", "Makeda", "Hirut", "Abena", "Efua",
			"Zuri", "Fatou", "Nomvula"],
		"s": ["Mensah", "Okafor", "Adeyemi", "Nkosi", "Dlamini", "Traoré", "Keita", "Mwangi", "Otieno", "Kamau", "Abebe", "Bekele", "Owusu",
			"Balogun", "Ndlovu", "Sesay", "Camara", "Boateng", "Achieng", "Zulu", "Diop", "Sarr"] },
	{ "region": "medio_oriente", "weight": 1.6,
		"m": ["Omar", "Karim", "Youssef", "Hassan", "Samir", "Rashid", "Farid", "Nabil", "Emre", "Cem", "Dariush", "Reza", "Ilan", "Avi",
			"Selim", "Walid"],
		"f": ["Layla", "Yasmin", "Samira", "Nadia", "Amira", "Zeynep", "Elif", "Shirin", "Parisa", "Noa", "Rania", "Dalia", "Leila", "Defne",
			"Tamar", "Maryam"],
		"s": ["Haddad", "Mansour", "Khoury", "Hakimi", "Rahimi", "Yilmaz", "Demir", "Kaya", "Aydin", "Shapira", "Benali", "Karimi", "Farahani",
			"Sabbagh", "Najjar", "Toprak", "Ozkan", "Ben Ami", "Azoulay", "Tehrani"] },
	{ "region": "asia", "weight": 1.1,      # Cina
		"m": ["Wei", "Jian", "Ming", "Hao", "Feng", "Lei", "Tao", "Bo", "Zhen", "Qiang", "Yong", "Gang"],
		"f": ["Mei", "Lan", "Xiu", "Ying", "Hua", "Jing", "Yan", "Fang", "Qing", "Lihua", "Xia", "Min"],
		"s": ["Wang", "Li", "Zhang", "Liu", "Chen", "Yang", "Huang", "Zhao", "Wu", "Zhou", "Xu", "Sun", "Lin", "Guo", "He", "Tang", "Deng",
			"Fu"] },
	{ "region": "asia", "weight": 0.8,      # Corea
		"m": ["Min-jun", "Ji-ho", "Seung", "Hyun-woo", "Tae-yang", "Sang-min", "Jae", "Dae-jung", "Kwang", "Jun-seo"],
		"f": ["Ji-woo", "Seo-yeon", "Min-seo", "Ha-eun", "Soo-jin", "Eun-ji", "Hye-jin", "Bo-ra", "Sun-hee", "Mi-kyung"],
		"s": ["Kim", "Lee", "Park", "Choi", "Jung", "Kang", "Cho", "Yoon", "Jang", "Lim", "Han", "Shin", "Seo", "Baek"] },
	{ "region": "asia", "weight": 1.1,      # India e dintorni
		"m": ["Arjun", "Rohan", "Vikram", "Sanjay", "Ravi", "Kiran", "Naveen", "Farhan", "Suresh", "Ashok", "Dev", "Harish"],
		"f": ["Priya", "Anjali", "Kavita", "Meera", "Lakshmi", "Nisha", "Sunita", "Asha", "Tara", "Ritu", "Indira", "Shreya"],
		"s": ["Sharma", "Patel", "Singh", "Gupta", "Reddy", "Nair", "Iyer", "Desai", "Banerjee", "Rao", "Joshi", "Malhotra", "Rahman",
			"Chaudhary", "Bhatt", "Pillai", "Verma", "Kulkarni"] },
	{ "region": "oceania", "weight": 1.6,      # Sud-est asiatico e Oceania
		"m": ["Minh", "Quang", "Bayu", "Arif", "Somchai", "Tane", "Wiremu", "Manaia", "Jarrah", "Kai", "Rangi", "Budi", "Lachlan", "Koa"],
		"f": ["Linh", "Thuy", "Huong", "Putri", "Dewi", "Siti", "Malee", "Aroha", "Moana", "Kirra", "Leilani", "Ngaire", "Tala", "Mahina"],
		"s": ["Nguyen", "Tran", "Pham", "Santoso", "Wijaya", "Siregar", "Reyes", "Dela Cruz", "Suwan", "Parata", "Ngata", "Tamihana", "Faleolo",
			"Kealoha", "Mitchell", "Harding", "Tupou", "Rahayu", "Srisai", "Vaea"] },
	# Qualche nome che non viene da nessuna parte: chi li riconosce, li riconosce
	{ "region": "", "weight": 0.5,
		"m": ["Amuro", "Char", "Judau", "Uso", "Loran", "Athrun"],
		"f": [],
		"s": [] },
]
## Ogni tanto il nome viene da un posto e il cognome da un altro
const MIXED_CHANCE := 0.12
## Quanto più spesso si presenta chi è della regione in cui sorge la base
const HOME_WEIGHT := 2.5

# --- Il Rivale e il suo Robot nero (StoryManager) ---

## Lo scienziato rivale: nome e cognome da cattivo dei cartoni animati
const RIVAL_MEN := ["Viktor", "Anton", "Konrad", "Ivor", "Lucian", "Magnus", "Ezra", "Casimir", "Leopold", "Silas", "Ulrich", "Bastian",
	"Ottavio", "Emeric", "Klaus", "Rurik", "Tiberio", "Egon", "Lothar", "Baldur", "Ignaz", "Gaspar"]
const RIVAL_WOMEN := ["Irma", "Morgana", "Ilse", "Selene", "Valeria", "Ottavia", "Katarina", "Ursula", "Drusilla", "Isolde", "Teodora",
	"Ottilia", "Zenobia", "Agrippina", "Ludmilla", "Hedda", "Ravenna", "Cosima", "Wilhelmina", "Perpetua", "Salomè", "Ermengarda"]
const RIVAL_SURNAMES := ["Raske", "Volkmar", "Korvin", "Straud", "Nakht", "Mordane", "Varga", "Krell", "Ostrander", "Vexler", "Malvern", "Ravik",
	"Sarkan", "Halloran", "Kessler", "Radek", "Szarka", "Lazare", "Baskar", "Vukan", "Strand", "Wolfram", "Grauberg", "Nerval", "Karst",
	"Falkenrath", "Obrecht", "Sturm", "Tenebris", "Vandermeer", "Zoller", "Cagliostri", "Morgenrot", "Skarn", "Belmonte", "Ashgrove"]
## Il Robot nero: due pezzi, alla giapponese o in latino
const BLACK_ROBOTS := [
	{ "first": ["Kuro", "Yami", "Tetsu", "Oni", "Kage", "Zan", "Doku", "Jigoku", "Kiba", "Shura", "Hagane", "Mugen", "Toku"],
		"second": ["gane", "maru", "jin", "ou", "ryu", "zan", "kage", "shin", "hebi", "tora", "rai"], "join": "" },
	{ "first": ["Umbra", "Nox", "Corvus", "Obsidian", "Tenebra", "Basalto", "Ebano", "Vesper", "Eclisse", "Antracite", "Necros", "Ferox"],
		"second": ["Zero", "Rex", "Imperator", "Omega", "Magnus", "Victor", "Ultor", "Maximus", "XIII"], "join": " " },
]
