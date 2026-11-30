class GetAgeUseCase
  BIRTH_DATE = Date.new(1997, 1, 14)

  def execute
    today = Time.current.to_date
    age = today.year - BIRTH_DATE.year

    today < BIRTH_DATE.change(year: today.year) ? age - 1 : age
  end
end
