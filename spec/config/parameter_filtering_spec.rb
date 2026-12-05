# frozen_string_literal: true

RSpec.describe ActiveSupport::ParameterFilter do
  it "filters precise location parameters from request logs" do
    filter =
      described_class.new(Rails.application.config.filter_parameters)

    filtered =
      filter.filter(
        latitude: 31.2304,
        longitude: 121.4737,
        location_accuracy: 12.5
      )

    expect(filtered.values).to all(eq("[FILTERED]"))
  end
end
