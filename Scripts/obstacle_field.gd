extends Node2D


# Select the obstacle shape.
# 选择障碍物形状。

# 0 = Circle
# 1 = Rotated Box
# 2 = Capsule
# 3 = Union
# 4 = Ring
# 5 = Crescent
# 6 = Intersection

# const OBSTACLE_SHAPE := 0

# Obstacle configuration.
# 障碍物配置。
#
# First Vector4:
# Center X, Center Y, Radius, Shape ID.
#
# Second Vector4:
# Rotation, Velocity X, Velocity Y, Angular Velocity.
#
# 旋转角度使用弧度，速度暂时为零。
# Available obstacle shapes.
# 可用的障碍物形状。
enum ObstacleShape {
	CIRCLE = 0,
	BOX = 1,
	CAPSULE = 2,
	UNION = 3,
	RING = 4,
	CRESCENT = 5,
	INTERSECTION = 6
}

const OBSTACLES := [

	# Obstacle 0: Circle.
	# 障碍物 0：圆形。
	[
		Vector4(70.0, 80.0, 25.0, ObstacleShape.CIRCLE),
		Vector4(0.0,22.0, 0.0, 0.0)
	],

	# Obstacle 1: Box.
	# 障碍物 1：矩形。
	[
		Vector4(185.0, 80.0, 25.0, ObstacleShape.BOX),
		Vector4(0.0, 0.0, 0.0, 0.0)
	],

	# Obstacle 2: Capsule.
	# 障碍物 2：胶囊形。
	[
		Vector4(128.0, 190.0, 25.0, ObstacleShape.CAPSULE),
		Vector4(0.0, 0.0, 0.0, 0.8)
	]
]

# Angular frequency of oscillating translation.
# 往复平移运动的角频率。
const MOTION_FREQUENCY := 1.2

# Accumulated simulation time.
# 累积模拟时间。
var simulation_time := 0.0

# GPU storage buffer containing obstacle data.
# 存储障碍物数据的 GPU Storage Buffer。
var obstacle_buffer := RID()

# Wall velocity texture.
# 障碍物边界速度纹理。
var wall_velocity_texture: RID

func _pack_obstacles(
	time: float = 0.0
	) -> PackedByteArray:

	var data := PackedFloat32Array()

	# Calculate the current oscillation phase.
	# 计算当前往复运动的相位。
	var phase := time * MOTION_FREQUENCY
	
	for obstacle in OBSTACLES:
		var shape_data: Vector4 = obstacle[0]
		var motion_data: Vector4 = obstacle[1]

		# Read the initial linear velocity.
		# 读取初始线速度。
		var base_velocity := Vector2(
			motion_data.y,
			motion_data.z
		)

		# Calculate oscillating translation.
		# 计算往复平移运动。
		var displacement := (
			base_velocity *
			sin(phase) /
			MOTION_FREQUENCY
		)

		# Update obstacle position.
		# 更新障碍物位置。
		shape_data.x += displacement.x
		shape_data.y += displacement.y

		# Calculate the instantaneous linear velocity.
		# 计算当前时刻的瞬时线速度。
		var current_velocity := (
			base_velocity * cos(phase)
		)

		# Update linear velocity.
		# 更新线速度。
		motion_data.y = current_velocity.x
		motion_data.z = current_velocity.y

		# Update rotation angle using angular velocity.
		# 根据角速度更新旋转角度。
		motion_data.x += motion_data.w * time

		# Pack shape data and motion data.
		# 打包形状数据与运动数据。
		data.append_array(PackedFloat32Array([
			shape_data.x,
			shape_data.y,
			shape_data.z,
			shape_data.w,

			motion_data.x,
			motion_data.y,
			motion_data.z,
			motion_data.w
		]))

	# Keep the storage buffer valid when empty.
	# 当没有障碍物时，确保 Storage Buffer 仍然有效。
	if data.is_empty():
		data.resize(8)

	return data.to_byte_array()

# ============================================================
# Dynamic Obstacle Update / 动态障碍物更新
# ============================================================

func _update_obstacles(delta_time: float):

	# Advance simulation time.
	# 推进模拟时间。
	simulation_time += delta_time

	# Calculate and pack the current obstacle states.
	# 计算并打包当前障碍物状态。
	var obstacle_data := _pack_obstacles(
		simulation_time
	)

	# Update the existing GPU storage buffer.
	# 更新现有的 GPU Storage Buffer。
	var result := rd.buffer_update(
		obstacle_buffer,
		0,
		obstacle_data.size(),
		obstacle_data
	)

	if result != OK:
		return

	# Regenerate the collision and visualization textures.
	# 重新生成碰撞纹理与可视化纹理。
	_dispatch_obstacle()
	
# Simulation resolution and display size.
# 模拟分辨率与显示尺寸。
const RESOLUTION := 256
const DISPLAY_SIZE := Vector2(2048.0, 2048.0)

# Obstacle shape parameters in simulation grid units.
# 使用模拟网格单位定义障碍物形状。
# const OBSTACLE_CENTER := Vector2(128.0, 128.0)
# const OBSTACLE_RADIUS := 32.0

# Debug visualization settings.
# 调试可视化设置。
const SHOW_OBSTACLE_FIELD := false
const SHOW_OBSTACLES := true

# Assign init_obstacle.glsl in the Inspector.
# 在 Inspector 中指定 init_obstacle.glsl。
@export var obstacle_shader_file: RDShaderFile

# Rendering Device and GPU resources.
# Rendering Device 与 GPU 资源。
var rd: RenderingDevice

var obstacle_texture := RID()
var obstacle_shader := RID()
var obstacle_pipeline := RID()
var obstacle_uniform_set := RID()

# High-resolution texture for obstacle rendering.
# 用于障碍物渲染的高分辨率纹理。
var visual_texture := RID()

# Texture used by Godot's rendering system.
# 供 Godot 渲染系统使用的 Texture。
var preview_texture: Texture2DRD

# Emitted when the obstacle texture is ready.
# 当障碍物纹理准备完成时触发。
signal obstacle_ready(texture_rid: RID)

func _ready() -> void:
	if obstacle_shader_file == null:
		push_error("Obstacle shader is not assigned.")
		return

	# Create the preview texture wrapper.
	# 创建用于预览的纹理封装对象。
	preview_texture = Texture2DRD.new()

	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 10

	_initialize_preview_material()

	# Initialize GPU resources on the rendering thread.
	# 在渲染线程上初始化 GPU 资源。
	RenderingServer.call_on_render_thread(_initialize_gpu)


func _initialize_gpu() -> void:
	# Use the main Rendering Device.
	# 使用主 Rendering Device。
	rd = RenderingServer.get_rendering_device()

	if rd == null:
		return

	# Create and initialize the obstacle field.
	# 创建并初始化障碍物场。
	_create_obstacle_texture()
	_create_obstacle_pipeline()
	_dispatch_obstacle()

	# Publish the texture to the preview renderer.
	# 将纹理传递给预览渲染器。
	_publish_texture.call_deferred(obstacle_texture)


func _create_obstacle_texture():

	var texture_format := RDTextureFormat.new()

	texture_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D

	texture_format.depth = 1
	texture_format.array_layers = 1
	texture_format.mipmaps = 1

	texture_format.usage_bits = (
		RenderingDevice.TEXTURE_USAGE_STORAGE_BIT |
		RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	)


	# --------------------------------------------------------
	# Collision Texture / 碰撞纹理
	# --------------------------------------------------------

	texture_format.format = (
		RenderingDevice.DATA_FORMAT_R32_SFLOAT
	)

	texture_format.width = RESOLUTION
	texture_format.height = RESOLUTION

	obstacle_texture = rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


	# --------------------------------------------------------
	# Visualization Texture / 可视化纹理
	# --------------------------------------------------------

	texture_format.width = int(DISPLAY_SIZE.x)
	texture_format.height = int(DISPLAY_SIZE.y)

	visual_texture = rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


	# --------------------------------------------------------
	# Wall Velocity Texture / 边界速度纹理
	# --------------------------------------------------------

	texture_format.format = (
		RenderingDevice.DATA_FORMAT_R32G32_SFLOAT
	)

	texture_format.width = RESOLUTION
	texture_format.height = RESOLUTION

	wall_velocity_texture = rd.texture_create(
		texture_format,
		RDTextureView.new(),
		[]
	)


func _create_obstacle_pipeline():

	# Create the compute shader and pipeline.
	# 创建 Compute Shader 与 Pipeline。
	var shader_spirv := obstacle_shader_file.get_spirv()

	obstacle_shader = rd.shader_create_from_spirv(
		shader_spirv
	)

	obstacle_pipeline = rd.compute_pipeline_create(
		obstacle_shader
	)


	# Create the obstacle storage buffer.
	# 创建障碍物 Storage Buffer。
	var obstacle_data := _pack_obstacles()

	obstacle_buffer = rd.storage_buffer_create(
		obstacle_data.size(),
		obstacle_data
	)


	# Binding 0: Collision texture.
	# 绑定 0：碰撞纹理。
	var obstacle_uniform := RDUniform.new()

	obstacle_uniform.uniform_type = (
		RenderingDevice.UNIFORM_TYPE_IMAGE
	)

	obstacle_uniform.binding = 0
	obstacle_uniform.add_id(obstacle_texture)


	# Binding 1: Visualization texture.
	# 绑定 1：可视化纹理。
	var visual_uniform := RDUniform.new()

	visual_uniform.uniform_type = (
		RenderingDevice.UNIFORM_TYPE_IMAGE
	)

	visual_uniform.binding = 1
	visual_uniform.add_id(visual_texture)


	# Binding 2: Obstacle storage buffer.
	# 绑定 2：障碍物 Storage Buffer。
	var buffer_uniform := RDUniform.new()

	buffer_uniform.uniform_type = (
		RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	)

	buffer_uniform.binding = 2
	buffer_uniform.add_id(obstacle_buffer)


	# Binding 3: Wall velocity texture.
	# 绑定 3：边界速度纹理。
	var velocity_uniform := RDUniform.new()

	velocity_uniform.uniform_type = (
		RenderingDevice.UNIFORM_TYPE_IMAGE
	)

	velocity_uniform.binding = 3
	velocity_uniform.add_id(wall_velocity_texture)


	# Create the uniform set.
	# 创建 Uniform Set。
	obstacle_uniform_set = rd.uniform_set_create(
		[
			obstacle_uniform,
			visual_uniform,
			buffer_uniform,
			velocity_uniform
		],
		obstacle_shader,
		0
	)


func _dispatch_obstacle() -> void:

	# Cover both simulation and visual textures.
	# 确保 Dispatch 覆盖模拟纹理与视觉纹理。
	var groups_x := ceili(
		maxf(float(RESOLUTION), DISPLAY_SIZE.x) / 8.0
	)

	var groups_y := ceili(
		maxf(float(RESOLUTION), DISPLAY_SIZE.y) / 8.0
	)

	# Record compute commands.
	# 记录 Compute 命令。
	var compute_list := rd.compute_list_begin()

	rd.compute_list_bind_compute_pipeline(
		compute_list,
		obstacle_pipeline
	)

	rd.compute_list_bind_uniform_set(
		compute_list,
		obstacle_uniform_set,
		0
	)

	rd.compute_list_dispatch(
		compute_list,
		groups_x,
		groups_y,
		1
	)

	rd.compute_list_end()


func _publish_texture(texture_rid: RID) -> void:

	if not is_inside_tree():
		return

	if not texture_rid.is_valid():
		return

	# Display the collision mask in debug mode.
	# 在 Debug 模式下显示碰撞遮罩。
	if SHOW_OBSTACLE_FIELD:

		preview_texture.texture_rd_rid = texture_rid

	else:

		# Display the smooth high-resolution texture.
		# 显示平滑的高分辨率纹理。
		preview_texture.texture_rd_rid = visual_texture

	queue_redraw()

	# Always send the binary collision texture to the solver.
	# 始终向流体求解器传递二值碰撞纹理。
	obstacle_ready.emit(texture_rid)


func _initialize_preview_material() -> void:
	# Create a material for obstacle visualization.
	# 创建用于障碍物可视化的材质。
	var shader := Shader.new()

	shader.code = """
		shader_type canvas_item;
		render_mode unshaded;

		uniform bool show_obstacle_field = true;

		void fragment()
		{
			float mask = texture(TEXTURE, UV).r;

			if (show_obstacle_field)
			{
				COLOR = vec4(vec3(mask), 1.0);
			}
			else
			{
				COLOR = vec4(vec3(0.4), mask);
			}
		}
	"""

	var preview_material := ShaderMaterial.new()
	preview_material.shader = shader

	preview_material.set_shader_parameter(
		"show_obstacle_field",
		SHOW_OBSTACLE_FIELD
	)

	material = preview_material


func _draw() -> void:
	# Skip drawing if visualization is disabled.
	# 如果禁用了可视化，则跳过绘制。
	if not SHOW_OBSTACLE_FIELD and not SHOW_OBSTACLES:
		return

	if preview_texture == null:
		return

	if not preview_texture.texture_rd_rid.is_valid():
		return

	# Display the obstacle texture.
	# 显示障碍物纹理。
	draw_texture_rect(
		preview_texture,
		Rect2(Vector2.ZERO, DISPLAY_SIZE),
		false
	)


func _exit_tree() -> void:
	# Disconnect the preview texture.
	# 解除预览纹理与 GPU 纹理的关联。
	if preview_texture != null:
		preview_texture.texture_rd_rid = RID()

	# Release GPU resources on the rendering thread.
	# 在渲染线程上释放 GPU 资源。
	RenderingServer.call_on_render_thread(_free_gpu_resources)


func _free_gpu_resources():

	if rd == null:
		return

	# Free the uniform set first.
	# 首先释放 Uniform Set。
	if rd.uniform_set_is_valid(obstacle_uniform_set):

		rd.free_rid(obstacle_uniform_set)


	# Free the remaining GPU resources.
	# 释放剩余的 GPU 资源。
	for resource in [
		obstacle_pipeline,
		obstacle_shader,
		obstacle_texture,
		visual_texture,
		wall_velocity_texture,
		obstacle_buffer
	]:

		if resource.is_valid():

			rd.free_rid(resource)
