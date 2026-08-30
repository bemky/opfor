# A Sleeper user account. The person typing their username into Opfor is a
# Manager, and so is everyone else in their leagues.
class Manager < ApplicationRecord
  has_many :teams, dependent: :nullify
  has_many :leagues, through: :teams

  validates :sleeper_user_id, presence: true, uniqueness: true

  scope :by_username, ->(name) { where("LOWER(username) = ?", name.to_s.strip.downcase) }

  def name
    display_name.presence || username.presence || sleeper_user_id
  end

  def to_param
    sleeper_user_id
  end
end
