module ShowsHelper
  def show_state_or_country(show)
    if show.country.blank? || show.country == "United States"
      show.region
    else
      show.country
    end
  end

  def should_show_ticket_link?(show)
    show.status == "available" && (show.enddate? ? show.enddate : show.date) >= Date.today
  end

  # only show for shows that are today or older
  def should_show_setlist_editor(show)
    (show.enddate? ? show.enddate : show.date) <= Date.today
  end

  # Past shows with no setlist of our own borrow setlist.fm's (see SetlistFm).
  def show_setlistfm?(show)
    SetlistFm.enabled? && should_show_setlist_editor(show) &&
      show.setlistings.none? { |setlisting| setlisting.song_id.present? }
  end

  # Stops for the tour map on the archive pages (app/javascript/tour_map.js),
  # in date order. `start`/`end` let the map group shows into tours, and
  # `setlist` and `comments` match the callouts in shows/_shows_table. Shows without coordinates are left off the map.
  def tour_map_stops(shows)
    shows.select { |show| show.latitude.present? && show.longitude.present? }
         .sort_by { |show| [ show.date, show.id ] }
         .map do |show|
      {
        lat: show.latitude.to_f,
        lng: show.longitude.to_f,
        venue: show.venue,
        place: [ show.city, show_state_or_country(show) ].compact_blank.join(", "),
        date: show.date.strftime("%b %-d, %Y"),
        start: show.date.iso8601,
        end: show.enddate&.iso8601,
        setlist: show.setlistings.first&.song.present?,
        comments: show.posts.count(&:visible?),
        url: show_path(show)
      }
    end
  end
end
