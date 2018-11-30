# -*- encoding: utf-8 -*-

import os
import re
import json
import xmltodict

# default dirs
xml_dir = os.path.join("Xml", "tables", "master")
jp_xml_dir = os.path.join("jp", xml_dir)
en_xml_dir = os.path.join("en", xml_dir)
kc3_trans_base_dir = "kc3-translations"
kc3_trans_dir = os.path.join(kc3_trans_base_dir, "data")
kc3_en_dir = os.path.join(kc3_trans_dir, "en")
kc3_jp_dir = os.path.join(kc3_trans_dir, "jp")

# maybe kc3 translation should be a submodule, choose language as a argument

def ships(lang='en'): # translate all ship names
	# open xml
	shipxml = xmltodict.parse(open(os.path.join(jp_xml_dir, 'mst_ship.xml'), 'rb'))

	# get KC3 JSON, kanji name as key and translation as value
	shiplist = json.load(open(os.path.join(kc3_trans_dir, lang, 'ships.json'), 'r'))

	# replace all names with corresponding unicode string
	for item in shipxml['mst_ship_data']['mst_ship']:
		# actually, don't rename Nashi, game crashes if it can't find it
		#if item['Name'] == 'なし': # None
			#item['Name'] = 'None'
			#print(item['Id'], item['Name'])
			#continue

		# 544 装甲空母鬼 = Armored Carrier Demon
		if item['Name'] == u"装甲空母鬼":
			item['Name'] = 'Armored Carrier Demon'
			print(item['Id'], item['Name'])
			continue

		# 545 装甲空母姫 = Armored Carrier Priness
		if item['Name'] == u"装甲空母姫":
			item['Name'] = 'Armored Carrier Princess'
			print(item['Id'], item['Name'])
			continue

		# 650 運河棲姫 = Canal Princess, unique to Vita
		if item['Name'] == u"運河棲姫":
			item['Name'] = 'Canal Princess'
			print(item['Id'], item['Name'])
			continue
		
		try:
			# render Kai and Ni to romaji with space separation
			# also render 甲 (corresponds to https://en.wikipedia.org/wiki/Celestial_stem ) as A... (in the future 乙: B, 丙: C, 丁: D)
			item['Name'] = item['Name'].replace(u'改', ' Kai').replace(u'二', ' Ni').replace(u'甲', ' A')
			
			# since event specifics only start from ID 901, only start checking if it is greater than this
			if int(item['Id']) >= 901:
				events = {u"年末": "Year-end", u"正月": "New_Year", u"梅雨": "Rainy_Season", u"夏": "Summer", u"秋": "Autumn", "Valentine": "Valentine", "Xmas": "Xmas"} # underscore as scaffolding
				for event in events.keys():
					if item['Name'].find(event) != -1:
						processed = item['Name'].replace(event, event + " ")
						fullname = processed.split()
						fullname[0] = events[event].replace("_", " ")
						translation = shiplist[fullname[1]]
						fullname[1] = translation
						item["Name"] = " ".join(fullname)
						break # name found, no more searching needed
			else:
				# split full name into components
				fullname = item['Name'].split()
				
				# take kanji name (without trailing words) and match to translation
				translation = shiplist[fullname[0]]
				if len(fullname) == 1: # just write base name
					item['Name'] = translation
				else: # add trailing kai and ni with spaces
					fullname[0] = translation
					item['Name'] = " ".join(fullname)
			
		except KeyError: # if name doesn't exist, don't edit
			pass
		
		print(item['Id'], item['Name'])

	# save changes to file
	print("Saving changes shown above to :", os.path.join(lang, xml_dir, 'mst_ship.xml'))
	filedata = xmltodict.unparse(shipxml, pretty=True).encode('UTF-8')
	filedata = filedata.replace('<Yomi></Yomi>', '<Yomi />') # in memory but should be small
	with open(os.path.join(lang, xml_dir, 'mst_ship.xml'), 'wb') as f:
		f.write(filedata)

def slot_items(lang='en'):
	# open xml
	itemxml = xmltodict.parse(open(os.path.join(jp_xml_dir, 'mst_slotitem.xml'), 'rb'))

	# get KC3 JSON, kanji name as key and translation as value
	itemlist = json.load(open(os.path.join(kc3_trans_dir, lang, 'items.json'), 'r'))

	# replace all names with corresponding unicode string
	for item in itemxml['mst_slotitem_data']['mst_slotitem']:
		# take kanji name (without trailing words) and match to translation
		item['Name'] = itemlist[item['Name']]
		print(item['Id'], item['Name'])
	
	# save changes to file
	print("Saving changes shown above to :", en_xml_dir + 'mst_slotitem.xml')
	with open(os.path.join(lang, xml_dir, 'mst_slotitem.xml'), 'wb') as f:
		f.write(xmltodict.unparse(itemxml, pretty=True).encode('UTF-8'))

# needs to parse from wiki: 
#def quests(lang='en'):
	## open xml
	#xml_fname = 'mst_quest.xml'
	#xml = xmltodict.parse(open(os.path.join(jp_xml_dir, xml_fname), 'rb'))

	## get KC3 JSON, id as key and translation as value
	#list_fname = 'quests.json'
	#datalist = json.load(open(os.path.join(kc3_trans_dir, lang, list_fname), 'r'))

	## replace all names with corresponding unicode string
	#for item in xml['mst_quest_data']['mst_quest']:
		## take kanji name (without trailing words) and match to translation
		#item['Name'] = datalist[item['Id']]['Name']
		#item['Details'] = datalist[item['Id']]['Name']
		#print(item['Id'], item['Name'], item['Details'])
	
	## save changes to file
	#print("Saving changes shown above to :", os.path.join(lang, xml_dir, xml_fname))
	##with open(os.path.join(en_xml_dir, xml_fname), 'w') as f:
	##	f.write(xmltodict.unparse(xml, pretty=True))
	#print(xmltodict.unparse(xml, pretty=True))

# needs to parse from wiki: 
def quest_hash(lang='en'):
	# open xml
	xml_fname = 'mst_quest.xml'
	xml = xmltodict.parse(open(os.path.join(jp_xml_dir, xml_fname), 'rb'))

	# get KC3 JSON, name as key, id as value
	list_fname = 'quests.json'
	jp_datalist = json.load(open(os.path.join(kc3_jp_dir, list_fname), 'r'))
	name_hash = {}
	desc_hash = {}
	for key in jp_datalist.keys():
		name_hash[jp_datalist[key]['name']] = key
		desc_hash[jp_datalist[key]['desc']] = key
	
	datalist = json.load(open(os.path.join(kc3_trans_dir, lang, list_fname), 'r'))
	
	# replace all names with corresponding unicode string
	for item in xml['mst_quest_data']['mst_quest']:
		# take kanji name (without trailing words) and match to translation
		try: # first search for description
			# replace weird characters
			desc = item['Details'].replace(u'１', '1').replace(u'２', '2').replace(u'３', '3').replace(u'４', '4')
			orig_id = desc_hash[desc]
			translation = datalist[orig_id]
			item['Name'] = translation['name']
			item['Details'] = translation['desc']
		except KeyError:
			try: # first search for description
				# replace weird characters
				desc = item['Details'].replace(u'構', u'編')
				orig_id = desc_hash[desc]
				translation = datalist[orig_id]
				item['Name'] = translation['name']
				item['Details'] = translation['desc']
			except KeyError:
				try: # second search for name
					name = item['Name'].replace(u'第１次', u'第一次').replace(u'第２次', u'第二次').replace(u'１', '1').replace(u'２', '2').replace(u'３', '3').replace(u'４', '4')
					orig_id = name_hash[name]
					translation = datalist[orig_id]
					item['Name'] = translation['name']
					item['Details'] = translation['desc']
				except KeyError:
					print('KCV:', item['Id'], '\n', item['Name'], '\n', item['Details'])
	
	# save changes to file
	print("Saving changes shown above to :", os.path.join(lang, xml_dir, xml_fname))
	with open(os.path.join(lang, xml_dir, xml_fname), 'wb') as f:
		f.write(xmltodict.unparse(xml, pretty=True).encode('UTF-8'))
	#print(xmltodict.unparse(xml, pretty=True))

def stype(lang='en'):
	# open xml
	xml_fname = 'mst_stype.xml'
	xml = xmltodict.parse(open(os.path.join(jp_xml_dir, xml_fname), 'rb'))

	# get KC3 JSON, id as key and translation as value
	list_fname = 'stype.json'
	datalist = json.load(open(os.path.join(kc3_trans_dir, lang, list_fname), 'r'))

	# replace all names with corresponding unicode string
	for item in xml['mst_stype_data']['mst_stype']:
		# take kanji name (without trailing words) and match to translation
		item['Name'] = datalist[int(item['Id'])]
		print(item['Id'], item['Name'])
	
	# save changes to file
	print("Saving changes shown above to :", os.path.join(lang, xml_dir, xml_fname))
	with open(os.path.join(lang, xml_dir, xml_fname), 'w') as f:
		f.write(xmltodict.unparse(xml, pretty=True))

def quotes(lang='en'):
	# open xml
	xml_fname = 'mst_shiptext.xml'
	xml = xmltodict.parse(open(os.path.join(jp_xml_dir, xml_fname), 'rb'))

	# get KC3 JSON, id as key and translation as value
	datalist = json.load(open(os.path.join(kc3_trans_dir, lang, 'quotes.json'), 'r'))
	
	# get original ship name to help
	shipxml = xmltodict.parse(open(os.path.join(en_xml_dir, 'mst_ship.xml'), 'rb'))
	
	remodellist = json.load(open(os.path.join(kc3_trans_base_dir, 'tools', 'remodelGroups.json'), 'r'))
	
	remodels = {}
	for key, value in remodellist.iteritems():
		for id in value['group']:
			remodels[str(id)] = str(key)

	vita_kc3_map = { '463': '357' }

	# replace all names with corresponding unicode string
	for item in xml['mst_shiptext_data']['mst_shiptext']:
		if (item['Getmes'] == None) and (item['Sinfo'] == None):
			continue
		
		item_id = item['Id']
		if item_id in vita_kc3_map:
			item_id = vita_kc3_map[item_id]

		try:
			item['Getmes'] = datalist[item_id]['1'].replace(r'<br/>', r'\n').replace(r'<br />', r'\n')
		except KeyError: # if get message not found, check if kai
			if item_id in remodels:
				item_id2 = remodels[item_id]
			item['Getmes'] = datalist[item_id2]['1'].replace(r'<br/>', r'\n').replace(r'<br />', r'\n')
			pass
		
		try:
			item['Sinfo'] = datalist[item_id]['25'].replace(r'<br/>', r'\n').replace(r'<br />', r'\n')
		except KeyError: # ignore ship IDs with empty slots
			if item_id in remodels:
				item_id2 = remodels[item_id]
			item['Sinfo'] = datalist[item_id2]['25'].replace(r'<br/>', r'\n').replace(r'<br />', r'\n')
			pass

	
	# save changes to file
	print("Saving changes shown above to :", os.path.join(lang, xml_dir, xml_fname))
	filedata = xmltodict.unparse(xml, pretty=True).encode('UTF-8')
	filedata = re.sub(r'\<(\w+)\>\</(\w+)\>', r'<\1 />', filedata) # in memory but should be small
	with open(os.path.join(lang, xml_dir, xml_fname), 'wb') as f:
		f.write(filedata)

ships()
slot_items()
#quests()
quest_hash()
#stype()
quotes()
print("Changes compiled. To start over, replace the `Xml/` folder in `en/` with the one from `jp/`.")
