local List = {}

function List:new(o)
  o = o or {}
  setmetatable(o, self)
  self.__index = self
  o.first = 1
  o.last = o.n or #o
  return o
end

function List:length()
  return self.last - self.first + 1
end

function List:is_empty()
  return self.first > self.last
end

function List:head()
  return self:peek_left()
end

function List:first()
  return self:peek_left()
end

function List:peek_left()
  return self[self.first]
end

function List:tail()
  return self:peek_right()
end

function List:last()
  return self:peek_right()
end

function List:peek_right()
  return self[self.last]
end

function List:push_first(item)
  self:push_left(item)
end

function List:push_head(item)
  self:push_left(item)
end

function List:push_left(item)
  self.first = self.first - 1
  self[self.first] = item
end

function List:push_last(item)
  self:push_right(item)
end

function List:push_tail(item)
  self:push_right(item)
end

function List:push_right(item)
  self.last = self.last + 1
  self[self.last] = item
end

function List:pop_first()
  return self:pop_left()
end

function List:pop_head()
  return self:pop_left()
end

function List:pop_left()
  if self:is_empty() then error("List is empty", 2) end
  local item = self[self.first]
  self[self.first] = nil
  self.first = self.first + 1
  return item
end

function List:pop_last()
  return self:pop_right()
end

function List:pop_tail()
  return self:pop_right()
end

function List:pop_right()
  if self:is_empty() then error("List is empty", 2) end
  local item = self[self.last]
  self[self.last] = nil
  self.last = self.last - 1
  return item
end

function List:forward_iterate()
  local index = self.first
  return function()
    if index > self.last then return nil end
    local item = self[index]
    index = index + 1
    return item
  end
end

function List:backward_iterate()
  local index = self.last
  return function()
    if self.first > index then return nil end
    local item = self[index]
    index = index - 1
    return item
  end
end

function List:forward_pop_iterate()
  return function()
    if self.first > self.last then return nil end
    return self:pop_left()
  end
end

function List:backward_pop_iterate()
  return function()
    if self.first > self.last then return nil end
    return self:pop_right()
  end
end

return List
