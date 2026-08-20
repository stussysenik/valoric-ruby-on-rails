class User < ApplicationRecord
  has_secure_password

  has_many :workspaces, dependent: :destroy

  validates :email, presence: true, uniqueness: { case_sensitive: false },
            format: { with: /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/, message: "must be a valid email" }
  validates :name, presence: true, length: { maximum: 80 }
  validates :password, length: { minimum: 8 }, if: -> { new_record? || !password.nil? }

  before_save :downcase_email

  private

  def downcase_email
    self.email = email.to_s.strip.downcase
  end
end
