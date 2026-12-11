extends Node2D

# I wrote comments in English and Chinese. Please ignore the Chinese part. 
# --- Jiangwen N

# Notice: this script will not create any visual elements. This is just a test
# shader file. I use this file to build a very simple Compute Piepline in GPU.
# When running this script, you could find some output in within the Output panel
# in this engine.

# For the shader files, please use VSCode or other IDE to open this project.

# Called when the node is ready in the scene tree.
# 当节点在场景树中准备就绪时调用。
func _ready():

	# ==================================================
	# 1. Create Rendering Device
	# 1. 创建渲染设备
	# ==================================================

	# Create a local RenderingDevice for GPU computation.
	# 创建一个用于GPU计算的本地渲染设备。
	var rd := RenderingServer.create_local_rendering_device()


	# ==================================================
	# 2. Load Compute Shader
	# 2. 加载计算着色器
	# ==================================================

	# Load the imported GLSL shader resource.
	# 加载Godot已经导入的GLSL着色器资源。
	var shader_file: RDShaderFile = load("res://shaders/ComputeShader_test.glsl")

	# Get the compiled SPIR-V bytecode.
	# 获取编译后的SPIR-V字节码。
	var shader_spirv := shader_file.get_spirv()

	# Create a shader resource and obtain its RID.
	# 创建底层着色器资源并获得其资源句柄（RID）。
	var shader := rd.shader_create_from_spirv(shader_spirv)


	# ==================================================
	# 3. Create Storage Buffer
	# 3. 创建存储缓冲区
	# ==================================================

	# Prepare the input data on the CPU.
	# 在CPU端准备输入数据。
	var input_data := PackedFloat32Array([1.0, 2.0, 3.0, 4.0])

	# Convert the float array into a byte array.
	# 将浮点数数组转换为字节数组。
	var input_bytes := input_data.to_byte_array()

	# Create a storage buffer and upload the initial data.
	# 创建GPU存储缓冲区，并上传初始数据。
	var buffer := rd.storage_buffer_create(input_bytes.size(), input_bytes)


	# ==================================================
	# 4. Bind Storage Buffer
	# 4. 绑定存储缓冲区
	# ==================================================

	# Create a resource binding descriptor.
	# 创建一个资源绑定描述对象。
	var uniform := RDUniform.new()

	# Specify the resource type as a storage buffer.
	# 指定绑定的资源类型为存储缓冲区。
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER

	# Match the binding index declared in the shader.
	# 对应Shader中声明的binding索引。
	uniform.binding = 0

	# Associate the GPU buffer with this binding.
	# 将GPU缓冲区关联到当前绑定描述中。
	uniform.add_id(buffer)

	# Create a uniform set at descriptor set 0.
	# 创建索引为0的Uniform Set，对应Shader中的set = 0。
	var uniform_set := rd.uniform_set_create([uniform], shader, 0)


	# ==================================================
	# 5. Create Compute Pipeline
	# 5. 创建计算管线
	# ==================================================

	# Create a compute pipeline based on the shader.
	# 根据已经创建的Shader资源构建计算管线。
	var pipeline := rd.compute_pipeline_create(shader)


	# ==================================================
	# 6. Record Compute Commands
	# 6. 录制计算命令
	# ==================================================

	# Begin recording compute commands.
	# 开始录制GPU计算命令。
	var compute_list := rd.compute_list_begin()

	# Bind the compute pipeline to the current compute list.
	# 将计算管线绑定到当前的计算命令列表。
	rd.compute_list_bind_compute_pipeline(compute_list, pipeline)

	# Bind the uniform set to the compute pipeline.
	# 将Uniform Set绑定到计算管线。
	rd.compute_list_bind_uniform_set(compute_list, uniform_set, 0)

	# Dispatch one workgroup in each dimension.
	# 在X、Y、Z三个维度分别调度一个工作组。
	# Total invocations: 1 * 4 = 4.
	# 总共执行4个Shader线程实例。
	rd.compute_list_dispatch(compute_list, 1, 1, 1)

	# Finish recording compute commands.
	# 结束计算命令的录制。
	rd.compute_list_end()


	# ==================================================
	# 7. Execute GPU Commands
	# 7. 执行GPU命令
	# ==================================================

	# Submit the recorded commands to the GPU.
	# 将录制完成的计算命令提交给GPU。
	rd.submit()

	# Wait until the GPU finishes executing the commands.
	# 阻塞CPU，直到GPU完成计算。
	rd.sync()


	# ==================================================
	# 8. Read Results
	# 8. 读取计算结果
	# ==================================================

	# Read the storage buffer back from GPU to CPU.
	# 将存储缓冲区中的数据从GPU读回CPU。
	var output_bytes := rd.buffer_get_data(buffer)

	# Convert the byte array back into a float array.
	# 将字节数组重新转换为浮点数数组。
	var output_data := output_bytes.to_float32_array()

	# Print the original input and computed output.
	# 打印原始输入数据以及GPU计算后的输出数据。
	print("Input: ", input_data)
	print("Output: ", output_data)


	# ==================================================
	# 9. Release GPU Resources
	# 9. 释放GPU资源
	# ==================================================

	# Release the uniform set.
	# 释放资源绑定集合。
	rd.free_rid(uniform_set)

	# Release the compute pipeline.
	# 释放计算管线。
	rd.free_rid(pipeline)

	# Release the storage buffer.
	# 释放存储缓冲区。
	rd.free_rid(buffer)

	# Release the shader resource.
	# 释放着色器资源。
	rd.free_rid(shader)

	# Destroy the local RenderingDevice.
	# 销毁本地渲染设备。
	rd.free()
