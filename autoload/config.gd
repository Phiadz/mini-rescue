extends Node
# Config: toàn bộ tham số cân bằng của game (Tài liệu chốt, Phần 1).
# Không đặt class_name (script autoload). Chỉ số đợt (wave index) tính từ 0.

# --- Bản đồ và tuyến ---
const MAP_PATH := 'res://data/map_saigon.json'
const EDGE_LIMIT_START := 50  # hạn mức tính theo số ô đường

# --- Lưới đường: bản đồ 1280 × 720 chia ô vuông ---
const CELL_SIZE := 40
const GRID_COLS := 32
const GRID_ROWS := 18

# --- Tốc độ phương tiện (px/giây) ---
const TRUCK_SPEED := 180.0
const BOAT_SPEED := 135.0
const MOTORBIKE_SPEED := 220.0
const CAR_SPEED := 160.0

const HIGHWAY_SPEED_FACTOR := 1.5
# Pixels per second squared, indexed by Types.VehicleType in enum order.
const ACCELERATION := [95.0, 95.0, 170.0, 120.0]
const BRAKING := [290.0, 210.0, 380.0, 340.0]

# --- Lũ ---
const SHALLOW_MAX := 15.0
const DEEP_FLOOD_REACH := 3  # cardinal cells connected to a water source
const BOAT_CHANNEL_MIN_DEPTH := SHALLOW_MAX  # marked land corridors open at DEEP
const FLOOD_TICK := 0.25
const WARNING_SECONDS := 5.0
# Lũ lan theo ô: ô có độ cao tới SEA_MAX_ELEVATION là biển, mặt nước biển dâng rồi rút theo WAVES.
# Mỗi FLOOD_TICK, ô kề một ô đã ngập ít nhất FLOOD_SPILL_DEPTH thì mặt nước dâng dần về phía ô đó,
# nhanh nhất FLOOD_SPREAD_RATE đơn vị độ cao mỗi giây, không vượt mặt nước của ô nguồn.
const SEA_MAX_ELEVATION := 1.0
const FLOOD_SPILL_DEPTH := 1.0
const FLOOD_SPREAD_RATE := 3.0
# Nước rút: ô đất có mặt nước cao hơn mức cân bằng (mức cao nhất phải vượt qua trên đường ra biển thấp nhất) thì thoát
# về mức đó, nhanh nhất FLOOD_DRAIN_RATE mỗi giây; nước đọng trong hố trũng (bờ cao hơn mặt biển) thấm dần FLOOD_SEEP_RATE.
const FLOOD_DRAIN_RATE := 3.0
const FLOOD_SEEP_RATE := 0.5

# --- Đợt và ván chơi ---
const WAVE_COUNT := 3  # mốc sống sót mở endless (wave 1..3)
const WAVE_DURATION := 120.0
# Mỗi đợt: WAVE_RISE_TIME giây đầu mặt nước dâng tới đỉnh water_peak, thời gian còn lại rút RECEDE_RATIO phần vừa dâng,
# nên mực nước nền vẫn tăng dần qua các đợt (25 -> 10, 45 -> 24, 65 -> ~40).
const WAVE_RISE_TIME := 80.0
const RECEDE_RATIO := 0.6
const BREAK_DURATION := 15.0
const MAX_FAILED := 3
const SOS_DEADLINE := 50.0

# --- Endless & Card Draft ---
const START_FERRIES := 1
const CARD_CHOICES_COUNT := 4
const REROLLS_PER_CARD := 2
const ENDLESS_WATER_PEAK := 65.0
const ENDLESS_SOS_INTERVAL_BASE := 1.6
const ENDLESS_SOS_INTERVAL_STEP := 0.15
const ENDLESS_SOS_INTERVAL_MIN := 0.8
const ENDLESS_SOS_MAX_BASE := 36
const ENDLESS_SOS_MAX_CAP := 48
const ENDLESS_HOUSE_INTERVAL_BASE := 4.5
const ENDLESS_HOUSE_INTERVAL_STEP := 0.25
const ENDLESS_HOUSE_INTERVAL_MIN := 2.5
const ENDLESS_FOOD_RATIO := 0.55
const CARD_INFRA_WEIGHT_STEP := 0.15
const CARD_INFRA_WEIGHT_MAX_MULT := 2.0
const CARD_AMOUNT_SCALE_MAX := 3

const CARD_CATALOG := [
	{
		'id': &'road_supply',
		'title': '+20 Ô đường & Hàng',
		'icon_key': &'road_supply',
		'base_weight': 20.0,
		'rewards': [
			{'reward_id': Types.Reward.MORE_EDGES, 'amount': 20},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 11},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 11},
		],
	},
	{
		'id': &'supply_crate',
		'title': 'Kho dự trữ khẩn cấp',
		'icon_key': &'supply_crate',
		'base_weight': 14.0,
		'rewards': [
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 25},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 25},
		],
	},
	{
		'id': &'truck_fleet',
		'title': '+2 Xe tải & Lương thực',
		'icon_key': &'truck_fleet',
		'base_weight': 10.0,
		'rewards': [
			{'reward_id': Types.Reward.EXTRA_TRUCK, 'amount': 2},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 11},
		],
	},
	{
		'id': &'boat_fleet_ferry',
		'title': '+2 Ca-nô, Phà & Y tế',
		'icon_key': &'boat_fleet_ferry',
		'base_weight': 10.0,
		'rewards': [
			{'reward_id': Types.Reward.EXTRA_BOAT, 'amount': 2},
			{'reward_id': Types.Reward.FERRY, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 11},
		],
	},
	{
		'id': &'junction_kit',
		'title': 'Bộ nút giao & Hàng',
		'icon_key': &'junction_kit',
		'base_weight': 15.0,
		'rewards': [
			{'reward_id': Types.Reward.TRAFFIC_LIGHT, 'amount': 1},
			{'reward_id': Types.Reward.ROUNDABOUT, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 9},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 9},
		],
	},
	{
		'id': &'highway_ferry',
		'title': 'Cao tốc, Phà & Hàng',
		'icon_key': &'highway_ferry',
		'base_weight': 15.0,
		'rewards': [
			{'reward_id': Types.Reward.HIGHWAY, 'amount': 1},
			{'reward_id': Types.Reward.FERRY, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 9},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 9},
		],
	},
	{
		'id': &'boat_capacity',
		'title': 'Ca-nô 2 ngăn & Đường',
		'icon_key': &'boat_capacity',
		'base_weight': 10.0,
		'rewards': [
			{'reward_id': Types.Reward.MORE_EDGES, 'amount': 20},
			{'reward_id': Types.Reward.UPGRADE_BOAT_CAP, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_MEDICAL, 'amount': 11},
		],
	},
	{
		'id': &'truck_capacity',
		'title': 'Xe tải 2 ngăn & Đường',
		'icon_key': &'truck_capacity',
		'base_weight': 10.0,
		'rewards': [
			{'reward_id': Types.Reward.MORE_EDGES, 'amount': 20},
			{'reward_id': Types.Reward.UPGRADE_TRUCK_CAP, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 11},
		],
	},
	{
		'id': &'road_highway',
		'title': 'Đường & Cao tốc',
		'icon_key': &'road_highway',
		'base_weight': 10.0,
		'rewards': [
			{'reward_id': Types.Reward.MORE_EDGES, 'amount': 20},
			{'reward_id': Types.Reward.HIGHWAY, 'amount': 1},
			{'reward_id': Types.Reward.STOCK_FOOD, 'amount': 10},
		],
	},
]

# --- Giao hàng, kho, SOS ---
const DELIVERY_TIME := 0.5
const SOS_COOLDOWN := 3.0
const STOCK_START := 50
const STOCK_MAX := 999
const STOCK_REGEN := 0.0
const MAX_PRIORITIZED := 2

# --- Xe dân (xe máy, ô tô con của từng nhà) ---
const CIVILIAN_LOAD_TIME := 0.3    # giây nhận hàng ở kho
const MOTORBIKE_RATIO := 0.45      # 45% nhà có xe máy, còn lại là ô tô con (nhiều ô tô hơn để dễ thấy ùn tắc)
const CIVILIAN_FADE_TIME := 0.25   # giây mờ dần khi xe gặp ngập và biến mất

# --- Nâng cấp tải trọng xe cứu hộ ---
const TRUCK_CAPACITY_DEFAULT := 1
const BOAT_CAPACITY_DEFAULT := 1
const CAPACITY_UPGRADED := 2
const MULTIDROP_RADIUS := 120.0    # px: hai SOS gần nhau trong bán kính này thì gom một chuyến

# --- Điểm ---
const POINTS := {0: 10, 1: 20}
const BONUS_RATIO := 1.5
const REWARD_EDGE_BONUS := 12  # số ô đường
const REWARD_VEHICLE_BONUS := 2  # số xe mỗi lần mua xe tải hoặc ca-nô ở cửa hàng

# --- Cửa hàng cứu trợ (mở trong lượt nghỉ giữa hai đợt) ---
# Mỗi SOS cứu được cộng vào quỹ đúng bằng số điểm nhận được; mua hàng chỉ trừ quỹ, không trừ điểm.
# Khóa là Types.Reward: 0 MORE_EDGES (+REWARD_EDGE_BONUS ô đường), 1 EXTRA_TRUCK, 2 EXTRA_BOAT, 3 UPGRADE_TRUCK_CAP, 4 UPGRADE_BOAT_CAP.
const SHOP_PRICES := {0: 60, 1: 100, 2: 80, 3: 150, 4: 120}  # 3,4 là nâng cấp sức chứa phương tiện cứu hộ
const FUND_UNIT_VND := 10000000  # mỗi đơn vị quỹ hiển thị là 10 triệu đồng (chỉ để hiển thị)
const SHOP_PRICE_GROWTH := 1.5  # mỗi lần mua cùng một món trong ván, giá món đó nhân thêm (làm tròn 5)

# --- Hệ số tốc độ: SPEED_FACTOR[loại xe][trạng thái tuyến] ---
# Loại xe: 0 TRUCK, 1 BOAT, 2 MOTORBIKE, 3 CAR. Trạng thái tuyến: 0 DRY, 1 SHALLOW, 2 DEEP
const SPEED_FACTOR := {
	Types.VehicleType.TRUCK: [1.0, 0.5, 0.0],
	Types.VehicleType.BOAT: [0.0, 0.5, 1.0],  # ca-nô không lên đất khô; chạy trên sông (cạnh boat_only, luôn DEEP), đường ngập sâu, đường ngập nhẹ thì chậm
	Types.VehicleType.MOTORBIKE: [1.0, 0.4, 0.0],  # xe máy: lội chậm qua ngập nông, không đi ngập sâu
	Types.VehicleType.CAR: [1.0, 0.0, 0.0],  # ô tô con: chỉ đi đường khô
}

# --- Các đợt lũ (chỉ số 0, 1, 2) ---
# water_peak: mặt nước biển cao nhất của đợt (thang 0–100), tới sau WAVE_RISE_TIME giây rồi rút.
# sos_units: số phần hàng mỗi SOS cần; mỗi xe chở 1 phần. Mỗi nhà chỉ cần 1 xe (góp ý của Lộc: một xe tải đủ cho một nhà).
# house_interval: bản đồ có cổng thì cứ chừng ấy giây lại mọc thêm một nhà quanh một khu đã mở.
const WAVES := [
	{water_peak = 25.0, sos_interval = 3.0, sos_max = 24, sos_units = 1, house_interval = 7.5, food_ratio = 0.70, deadline_food = SOS_DEADLINE, deadline_medical = SOS_DEADLINE},
	{water_peak = 45.0, sos_interval = 2.2, sos_max = 30, sos_units = 1, house_interval = 5.5, food_ratio = 0.60, deadline_food = SOS_DEADLINE, deadline_medical = SOS_DEADLINE},
	{water_peak = 65.0, sos_interval = 1.6, sos_max = 36, sos_units = 1, house_interval = 4.5, food_ratio = 0.55, deadline_food = SOS_DEADLINE, deadline_medical = SOS_DEADLINE},
]

# Nhà mọc dần: mỗi khu (điểm có tên) có tối đa HOUSE_MAX_PER_DISTRICT nhà, cách khu tối đa HOUSE_RADIUS ô.
const HOUSE_MAX_PER_DISTRICT := 3
const HOUSE_RADIUS := 3

# --- Khảo sát: E điền link Google Form sau ---
var SURVEY_URL := 'https://docs.google.com/forms/d/e/1FAIpQLSdjOjb0RipPcebnFNh5uKQh2SgIuu_9ysoWz64FoBmw0bJSZQ/viewform'

func base_speed(vehicle_type: int) -> float:
	match vehicle_type:
		Types.VehicleType.TRUCK: return TRUCK_SPEED
		Types.VehicleType.BOAT: return BOAT_SPEED
		Types.VehicleType.MOTORBIKE: return MOTORBIKE_SPEED
		Types.VehicleType.CAR: return CAR_SPEED
	return TRUCK_SPEED


# Tier áp lực cho wave endless (wave_number >= 4) và draft (draft trước wave 1..4 dùng tier 1).
func get_pressure_tier(wave_number: int) -> int:
	if wave_number < 4:
		return 1
	return floori(float(wave_number - 4) / 2.0) + 1


# Cấu hình đợt theo chỉ số 1-based: wave 1..3 giữ nguyên WAVES; wave >= 4 sinh theo pressure_tier và chu kỳ 3 wave dâng – 3 wave rút.
func get_wave_profile(wave_number: int) -> Dictionary:
	var n := maxi(wave_number, 1)
	if n <= WAVES.size():
		var base: Dictionary = WAVES[n - 1].duplicate()
		base['flood_receding'] = false
		return base
	var cycle_waves := maxi(WAVES.size(), 1)
	var cycle_pos := (n - 1) % (cycle_waves * 2)
	var flood_receding := cycle_pos >= cycle_waves
	var water_peak: float = 0.0 if flood_receding else float(WAVES[cycle_pos].water_peak)
	var t := get_pressure_tier(n)
	return {
		'water_peak': water_peak,
		'flood_receding': flood_receding,
		'sos_interval': maxf(ENDLESS_SOS_INTERVAL_MIN, ENDLESS_SOS_INTERVAL_BASE - ENDLESS_SOS_INTERVAL_STEP * float(t)),
		'sos_max': mini(ENDLESS_SOS_MAX_CAP, ENDLESS_SOS_MAX_BASE + t * 2),
		'sos_units': 1,
		'house_interval': maxf(ENDLESS_HOUSE_INTERVAL_MIN, ENDLESS_HOUSE_INTERVAL_BASE - ENDLESS_HOUSE_INTERVAL_STEP * float(t)),
		'food_ratio': ENDLESS_FOOD_RATIO,
		'deadline_food': SOS_DEADLINE,
		'deadline_medical': SOS_DEADLINE,
	}
