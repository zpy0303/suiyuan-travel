-- 演示数据，与 Flutter 端 lib/data/mock_data.dart 保持一致。
-- 使用 ON DUPLICATE KEY UPDATE，可重复执行。
USE suiyuan_travel;

INSERT INTO users (id, device_id, nickname, avatar_color) VALUES
 (1,'demo-user-alan','阿岚','#5B8F72'),
 (2,'demo-user-xiaoman','小满','#C98A5B'),
 (3,'demo-user-laozhou','老周','#6C86B8')
ON DUPLICATE KEY UPDATE nickname=VALUES(nickname);

INSERT INTO spots
 (id,name,type,latitude,longitude,address,is_free,price_label,open_time,description,tip,image_url,gallery,tags,facilities,is_overnight,rating,rating_count,source)
VALUES
 ('s1','九溪烟树','sight',30.201000,120.106000,'杭州市西湖区九溪路 18 号',1,'免费','全天开放','藏在西湖群山里的一段溪谷，一路踩着石板过九道溪。','雨后两天最好看，记得穿防滑鞋。','assets/images/forest.jpg','["assets/images/forest.jpg","assets/images/lake.jpg","assets/images/tea.jpg"]','["溪谷徒步","拍照出片","宠物友好"]','["公共卫生间","步道","小卖部","宠物友好","无门票"]',NULL,4.8,2341,'manual'),
 ('s2','太子湾公园','sight',30.228000,120.136000,'杭州市西湖区南山路 5-1 号',1,'免费','全天开放 · 无需预约','一大片可以随便躺的草坪，背后是山，前面是水。','周末人多，想安静往琵琶洲一侧走。','assets/images/meadow.jpg','["assets/images/meadow.jpg","assets/images/tea.jpg","assets/images/forest.jpg"]','["大草坪","看日落","适合发呆"]','["公共卫生间","大草坪","便利店","无障碍","无门票"]',NULL,4.7,1896,'manual'),
 ('s3','灵隐飞来峰','sight',30.241000,120.101000,'杭州市西湖区法云弄 1 号',0,'¥45 起','07:00 – 18:15','山壁上几百尊石刻造像，苔痕和树根长在一起。','门票含飞来峰，灵隐寺需另购。','assets/images/sunset.jpg','["assets/images/sunset.jpg","assets/images/forest.jpg","assets/images/lake.jpg"]','["石窟造像","古寺","需购票"]','["售票处","公共卫生间","讲解导览","素食馆"]',NULL,4.9,4218,'manual'),
 ('s4','西溪国家湿地公园','sight',30.269000,120.065000,'杭州市西湖区天目山路 518 号',0,'¥80','08:00 – 17:30','坐一趟摇橹船穿过芦苇荡，水面很窄，两边全是鸟叫。','部分外围绿堤免费开放。','assets/images/lake.jpg','["assets/images/lake.jpg","assets/images/meadow.jpg","assets/images/night.jpg"]','["摇橹船","芦苇","观鸟"]','["售票处","游船","公共卫生间","餐饮","停车场"]',NULL,4.6,3102,'manual'),
 ('s5','龙井村茶园','sight',30.226000,120.108000,'杭州市西湖区龙井村',1,'免费','全天开放','一层一层的茶垄顺着山势铺开，十分钟就能俯瞰整片山谷。','采茶季山路较挤，建议步行或接驳。','assets/images/tea.jpg','["assets/images/tea.jpg","assets/images/forest.jpg","assets/images/sunset.jpg"]','["茶垄","山景","农家茶"]','["茶室","公共卫生间","徒步道","农家餐饮","无门票"]',NULL,4.5,1287,'manual'),
 ('c1','云栖竹径·星空营地','camp',30.198000,120.088000,'杭州市西湖区云栖路 8 号',0,'¥128 / 营位','全天 · 需提前预约','竹林边上的规整营位，夜里光污染少，抬头能看见星星。','周末营位紧张，建议提前 1 天确认。','assets/images/night.jpg','["assets/images/night.jpg","assets/images/lake.jpg","assets/images/meadow.jpg"]','["可过夜","有热水","看星星"]','["可过夜","24h 热水","电源","烧烤区","公共卫浴"]',1,4.8,862,'manual'),
 ('c2','九溪溪畔野营地','camp',30.203000,120.104000,'杭州市西湖区九溪路溪畔空地',1,'免费','全天 · 先到先得','溪边一小块平整草地，位子很少，去晚了大概率没地方。','无照明无水源，请带走全部垃圾。','assets/images/forest.jpg','["assets/images/forest.jpg","assets/images/tea.jpg","assets/images/lake.jpg"]','["野营","溪水","位子少"]','["可过夜","无电源","无卫生间","自带水源","请无痕露营"]',1,4.3,396,'manual'),
 ('c3','龙坞茶园观景营地','camp',30.185000,120.045000,'杭州市西湖区龙坞镇上城埭村',0,'¥88 / 车','06:00 – 23:00','正对茶园山谷的一排观景车位，早上云海起来时视野很好。','今日车位已满，限高 2.2 m。','assets/images/tea.jpg','["assets/images/tea.jpg","assets/images/meadow.jpg","assets/images/night.jpg"]','["茶园日出","车顶帐","需预约"]','["可过夜","饮用水","公共卫生间","限高 2.2m"]',1,4.6,541,'manual'),
 ('v1','之江大桥桥下停车区','van',30.175000,120.105000,'杭州市西湖区之江大桥北引桥下',1,'免费','全天开放','桥下大片硬化平地，遮雨挡晒，是床车圈子里口碑不错的免费过夜点。','靠内侧停放更安静，无电源无供水。','assets/images/night.jpg','["assets/images/night.jpg","assets/images/sunset.jpg","assets/images/forest.jpg"]','["床车过夜","平坦","有公厕"]','["可过夜","公共卫生间","平坦硬化","遮雨","不限高"]',1,4.4,733,'manual'),
 ('v2','转塘服务区外侧停车区','van',30.165000,120.070000,'杭州市西湖区转塘街道 320 国道旁',1,'免费','全天开放','晚上有照明，走两步就是 24 小时便利店和卫生间。','大货车夜间较多，建议停在里侧。','assets/images/sunset.jpg','["assets/images/sunset.jpg","assets/images/night.jpg","assets/images/meadow.jpg"]','["床车过夜","24h 便利店","有照明"]','["可过夜","24h 便利店","公共卫生间","夜间照明"]',1,4.1,418,'manual'),
 ('v3','西溪印象城地面停车场','van',30.280000,120.045000,'杭州市余杭区五常大道 1 号',0,'¥5 / 小时','07:00 – 23:00','白天歇脚、补给很方便，位子多，但晚上清场。','23:00 前需驶离，不能过夜。','assets/images/meadow.jpg','["assets/images/meadow.jpg","assets/images/lake.jpg","assets/images/tea.jpg"]','["白天休整","不可过夜","商场配套"]','["不可过夜","公共卫生间","商场餐饮","有监控"]',0,4.0,265,'manual'),
 ('c4','铜鉴湖湖畔草坪营地','camp',30.155000,120.055000,'杭州市西湖区双浦镇铜鉴湖',0,'¥68 / 车','08:00 – 22:00','湖边一整片缓坡草坪，日落方向正对水面，可以带狗。','湖边风大，天幕请加固。','assets/images/lake.jpg','["assets/images/lake.jpg","assets/images/meadow.jpg","assets/images/forest.jpg"]','["湖景","可带狗","可过夜"]','["可过夜","宠物友好","公共卫生间","饮用水"]',1,4.5,604,'manual')
ON DUPLICATE KEY UPDATE name=VALUES(name),rating=VALUES(rating),rating_count=VALUES(rating_count);

INSERT INTO parking_status (spot_id,available,total,source) VALUES
 ('c1',12,30,'operator'),('c2',3,8,'operator'),('c3',0,20,'operator'),
 ('v1',26,60,'operator'),('v2',8,15,'operator'),('v3',41,120,'operator'),
 ('c4',7,25,'operator')
ON DUPLICATE KEY UPDATE total=VALUES(total);

-- 两条打卡凭证，用于演示「评价必须来自真实到访」
INSERT INTO checkins
 (id,proof_code,user_id,spot_id,checkin_date,latitude,longitude,accuracy,distance_m,location_time,location_type,client_ip,risk_flags)
VALUES
 (1,'DEMO000001',1,'s3',CURDATE(),30.241100,120.101100,8.0,42.0,'2026-11-06 09:10:00','1','127.0.0.1','[]'),
 (2,'DEMO000002',2,'c1',CURDATE(),30.198100,120.088100,12.0,38.0,'2026-11-06 09:20:00','1','127.0.0.1','[]')
ON DUPLICATE KEY UPDATE proof_code=VALUES(proof_code);

-- 已隐藏评价（34 踩 / 9 赞）与「只差 1 踩」评价（19 踩 / 14 赞）
INSERT INTO reviews
 (id,spot_id,user_id,checkin_id,stars,content,photos,likes,dislikes,hidden,hidden_at,hide_reason)
VALUES
 (1,'s3',1,1,5,'临时起意来的，石刻比照片震撼，早上去几乎没人。','["assets/images/sunset.jpg"]',9,34,1,NOW(),'多人反馈与现场不符'),
 (2,'c1',2,2,5,'车位信息挺准，夜里很安静，早上被鸟叫醒。','["assets/images/night.jpg"]',14,19,0,NULL,NULL)
ON DUPLICATE KEY UPDATE content=VALUES(content),likes=VALUES(likes),dislikes=VALUES(dislikes);

INSERT INTO review_hide_events (review_id,trigger_dislikes,likes_at_trigger,action)
SELECT 1,34,9,'hide' FROM DUAL
WHERE NOT EXISTS (SELECT 1 FROM review_hide_events WHERE review_id=1 AND action='hide');
