require "rails_helper"

RSpec.describe GetAgeUseCase do
  it "counts the current year once the birthday has passed" do
    travel_to Time.utc(2026, 11, 30) do
      expect(described_class.new.execute).to eq(29)
    end
  end

  it "turns over on the birthday itself" do
    travel_to Time.utc(2027, 1, 14) do
      expect(described_class.new.execute).to eq(30)
    end
  end

  it "doesn't count the current year until the birthday" do
    travel_to Time.utc(2027, 1, 13) do
      expect(described_class.new.execute).to eq(29)
    end
  end
end
