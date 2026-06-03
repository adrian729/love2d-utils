local Lizard = {}
Lizard.__index = Lizard

local Vec2 = require 'vec2'
local Chain = require 'chain'
local Splines = require 'splines'

local body_color = { 58 / 255, 124 / 255, 165 / 255 }
local body_width = { 52, 58, 40, 60, 68, 71, 65, 50, 28, 15, 11, 9, 7, 7 };

local function getSidePoints(m, main_pos, secondary_pos)
  local dx = secondary_pos.x - main_pos.x
  local dy = secondary_pos.y - main_pos.y
  return Vec2:new(-dy, dx):setMagnitude(m) + main_pos, Vec2:new(dy, -dx):setMagnitude(m) + main_pos
end

local function scaleBodyWidth(scale)
  local scaled_body_width = {}
  for i, w in ipairs(body_width) do
    scaled_body_width[i] = scale * w
  end
  return scaled_body_width
end

function Lizard:new(origin, scale, speed)
  scale = scale or 1
  speed = speed or 200

  local lizard = setmetatable(
    {
      scale = 1,
      speed = speed,
      spine = Chain:new({
        target = origin,
        joint_count = 14,
        link_size = 64,
        angle_constraint = math.pi / 8,
      }),
      arms = { -- TODO: put from the start in the proper position
        Chain:new({ joint_count = 3, link_size = 52 }),
        Chain:new({ joint_count = 3, link_size = 52 }),
        Chain:new({ joint_count = 3, link_size = 36 }),
        Chain:new({ joint_count = 3, link_size = 36 }),
      },

      arm_desired = {
        Vec2:new(0, 0),
        Vec2:new(0, 0),
        Vec2:new(0, 0),
        Vec2:new(0, 0),
      },
      body_width = body_width,
    },
    self
  )

  lizard:setScale(scale)

  return lizard
end

function Lizard:distance(point)
  return self.spine.joints[1]:distance(point)
end

function Lizard:setScale(scale)
  scale = scale or 1
  if self.scale == scale then
    return
  end
  -- the new Chain:setScale is relative (multiplies link sizes), so feed it the
  -- ratio between the new and the current scale.
  local factor = scale / self.scale
  self.spine:setScale(factor)
  for _, arm in ipairs(self.arms) do
    arm:setScale(factor)
  end
  self.body_width = scaleBodyWidth(scale)
  self.scale = scale
end

local function resolveArms(self)
  local joints = self.spine.joints
  local arms = self.arms

  local idx_l = 1
  local idx_r = 2
  local body_idx = 4

  local desired_pos_1, desired_pos_2 = getSidePoints(
    self.scale * 80 + self.body_width[body_idx],
    joints[body_idx],
    joints[body_idx - 1]
  )
  if desired_pos_1:distance(self.arm_desired[idx_l]) > self.scale * 200 then
    self.arm_desired[idx_l] = desired_pos_1
  end
  if desired_pos_2:distance(self.arm_desired[idx_r]) > self.scale * 200 then
    self.arm_desired[idx_r] = desired_pos_2
  end
  local anchor_1, anchor_2 = getSidePoints(
    self.scale * -20 + self.body_width[body_idx],
    joints[body_idx],
    joints[body_idx - 1]
  )
  arms[idx_l].target = arms[idx_l].joints[1].pos:lerp(self.arm_desired[idx_l], 0.4)
  arms[idx_l].anchor = anchor_1
  arms[idx_l]:update()
  arms[idx_r].target = arms[idx_r].joints[1].pos:lerp(self.arm_desired[idx_r], 0.4)
  arms[idx_r].anchor = anchor_2
  arms[idx_r]:update()

  idx_l = 3
  idx_r = 4
  body_idx = 8

  desired_pos_1, desired_pos_2 = getSidePoints(
    self.scale * 80 + self.body_width[body_idx],
    joints[body_idx],
    joints[body_idx - 1]
  )
  if desired_pos_1:distance(self.arm_desired[idx_l]) > self.scale * 200 then
    self.arm_desired[idx_l] = desired_pos_1
  end
  if desired_pos_2:distance(self.arm_desired[idx_r]) > self.scale * 200 then
    self.arm_desired[idx_r] = desired_pos_2
  end
  anchor_1, anchor_2 = getSidePoints(
    self.scale * -20 + self.body_width[body_idx],
    joints[body_idx],
    joints[body_idx - 1]
  )
  arms[idx_l].target = arms[idx_l].joints[1].pos:lerp(self.arm_desired[idx_l], 0.4)
  arms[idx_l].anchor = anchor_1
  arms[idx_l]:update()
  arms[idx_r].target = arms[idx_r].joints[1].pos:lerp(self.arm_desired[idx_r], 0.4)
  arms[idx_r].anchor = anchor_2
  arms[idx_r]:update()
end

function Lizard:resolve(target_pos, dt)
  -- the new Chain has no built-in speed, so move the head target ourselves and
  -- then let FABRIK (Chain:update) drag the rest of the spine along.
  if self.spine.target:distance(target_pos) > 1 then
    self.spine.target = self.spine.target:deltaTarget(target_pos, self.speed * dt)
  end
  self.spine:update(dt)
  resolveArms(self)
end

local function cleanupPoints(points)
  local new_points = {}
  table.insert(new_points, points[1])
  for _, point in ipairs(points) do
    if point:distance(new_points[#new_points]) > 0.5 then
      table.insert(new_points, point)
    end
  end
  return new_points
end

local function createCurve(points)
  local curve = {}
  for _, point in ipairs(points) do
    table.insert(curve, point.x)
    table.insert(curve, point.y)
  end
  return curve
end

local function paintPolygon(points, bg_color, color)
  local color = color or bg_color

  love.graphics.setColor(bg_color[1], bg_color[2], bg_color[3])
  local curve = createCurve(cleanupPoints(points))
  local triangles = love.math.triangulate(curve)
  for _, triangle in ipairs(triangles) do
    love.graphics.polygon('fill', triangle)
  end

  love.graphics.setColor(color[1], color[2], color[3])
  love.graphics.line(curve)
end

local function drawBody(self)
  local joints = self.spine.joints
  local left = {}
  local right = {}

  local angle = (joints[1].pos - joints[2].pos):angle()

  local front = (joints[1].pos - joints[2].pos)
  front = front:setMagnitude(self.body_width[1] + self.spine.joints[1].link_size) + joints[2].pos
  table.insert(left, front)
  table.insert(right, front)
  local front_left = Vec2:fromAngle(angle - math.pi / 8)
  front_left = front_left:setMagnitude(self.body_width[1])
  front_left = front_left + joints[1].pos
  table.insert(left, front_left)
  local front_left_2 = Vec2:fromAngle(angle - math.pi / 4)
  front_left_2 = front_left_2:setMagnitude(self.body_width[1])
  front_left_2 = front_left_2 + joints[1].pos
  table.insert(left, front_left_2)
  local front_right = Vec2:fromAngle(angle + math.pi / 8)
  front_right = front_right:setMagnitude(self.body_width[1])
  front_right = front_right + joints[1].pos
  table.insert(right, front_right)
  local front_right_2 = Vec2:fromAngle(angle + math.pi / 4)
  front_right_2 = front_right_2:setMagnitude(self.body_width[1])
  front_right_2 = front_right_2 + joints[1].pos
  table.insert(right, front_right_2)

  for i = 1, #joints - 2, 1 do
    local side_1, side_2 = getSidePoints(self.body_width[i], joints[i], joints[i + 1])
    table.insert(left, side_1)
    table.insert(right, side_2)
  end

  local shape = {}
  for _, v in ipairs(left) do
    table.insert(shape, v)
  end
  for i = #right, 1, -1 do
    table.insert(shape, right[i])
  end

  local points = Splines:new(shape):render({ detail = 500, type = 'v2' })
  paintPolygon(points, body_color, { 1, 1, 1 })
end

function Lizard:draw()
  drawBody(self)
  for _, arm in ipairs(self.arms) do
    arm:draw()
  end
end

return Lizard
