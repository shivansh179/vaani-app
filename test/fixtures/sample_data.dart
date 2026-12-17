import 'package:vaani/data/models.dart';

/// One canonical sample dataset, used by every screen.
/// Fixes from the design review:
///  * The user (Arjun Shah) is no longer the same "Rahul Mehta" as the client.
///  * Priya Nair is Acme Traders' accounts contact on every screen.
///  * Task wording, counts and timestamps match the transcript.
///  * Dates are relative to "now", so weekdays are always right.
class SampleData {
  final List<Person> people;
  final List<Conversation> conversations;
  final List<TaskItem> tasks;

  SampleData._(this.people, this.conversations, this.tasks);

  static const conversationIds = {'c_client', 'c_standup', 'c_supplier'};
  static const personIds = {'rahul', 'priya', 'neha', 'vikram'};

  factory SampleData.build(DateTime now) {
    final me = Person(id: 'me', name: 'Arjun Shah', isMe: true);
    final rahul = Person(id: 'rahul', name: 'Rahul Mehta', org: 'Acme Traders', colorIndex: 0);
    final priya = Person(id: 'priya', name: 'Priya Nair', org: 'Acme Traders · Accounts', colorIndex: 1);
    final neha = Person(id: 'neha', name: 'Neha Kapoor', colorIndex: 2);
    final vikram = Person(id: 'vikram', name: 'Vikram Rao', org: 'Rao Packaging', colorIndex: 3);

    DateTime roundDown(DateTime d) => DateTime(d.year, d.month, d.day, d.hour, d.minute - d.minute % 5);
    final callStart = roundDown(now.subtract(const Duration(minutes: 90)));
    final standupStart = roundDown(callStart.subtract(const Duration(hours: 6, minutes: 30)));
    final supplierStart = roundDown(now.subtract(const Duration(days: 3, hours: 2)));

    final tomorrow11 = DateTime(now.year, now.month, now.day + 1, 11);
    final inTwoDays = DateTime(now.year, now.month, now.day + 2);
    final daysToMonday = (DateTime.monday - now.weekday + 7) % 7;
    final nextMonday11 = DateTime(now.year, now.month, now.day + (daysToMonday == 0 ? 7 : daysToMonday), 11);
    final today6pm = DateTime(now.year, now.month, now.day, 18);

    final clientCall = Conversation(
      id: 'c_client',
      title: 'Client call – Rahul Mehta',
      mode: Mode.sales,
      startedAt: callStart,
      length: const Duration(minutes: 32, seconds: 10),
      language: 'Hinglish',
      peopleIds: ['rahul', 'priya', 'me'],
      keyPoints: [
        'Rahul agreed to ₹1,20,000 for 50 units, delivery by 20 Dec',
        'Invoice to be raised in Acme Traders\' name — Priya will share GST details',
        'Rahul asked for 2% discount if paid within 7 days',
        'Next call fixed for Monday at 11:00 am',
      ],
      decisions: ['Price locked at ₹2,400 per unit', 'Delivery from Pune warehouse'],
      moments: [
        Moment(at: const Duration(minutes: 3, seconds: 12), label: 'Pricing discussed'),
        Moment(at: const Duration(minutes: 9, seconds: 40), label: 'Deadline: tomorrow 11 am'),
      ],
      transcript: [
        TranscriptLine(
          speakerId: 'rahul',
          at: const Duration(seconds: 12),
          text: 'Haan, so the order is 50 units, right? Price ₹2,400 per unit chalega.',
        ),
        TranscriptLine(
          speakerId: 'me',
          at: const Duration(seconds: 31),
          text: 'Yes, aur delivery 20 December tak ho jayegi from Pune.',
        ),
        TranscriptLine(
          speakerId: 'rahul',
          at: const Duration(minutes: 1, seconds: 5),
          text: 'Kal tak revised proposal bhej dena, okay? GST invoice Acme Traders ke naam pe.',
          lowConfidenceWord: 'Acme',
        ),
        TranscriptLine(
          speakerId: 'priya',
          at: const Duration(minutes: 2, seconds: 14),
          text: 'ठीक है, मैं GST की डिटेल्स कल भेज दूँगी।',
        ),
        TranscriptLine(
          speakerId: 'rahul',
          at: const Duration(minutes: 2, seconds: 40),
          text: 'Aur agar 7 din mein payment ho jaye toh 2% discount de sakte ho?',
        ),
        TranscriptLine(
          speakerId: 'me',
          at: const Duration(minutes: 3, seconds: 2),
          text: 'Done. Monday 11 baje next call rakhte hain.',
        ),
      ],
    );

    final standup = Conversation(
      id: 'c_standup',
      title: 'Team stand-up',
      mode: Mode.general,
      startedAt: standupStart,
      length: const Duration(minutes: 14),
      language: 'English',
      peopleIds: ['neha', 'me'],
      keyPoints: ['Dispatch for Acme order planned from Pune', 'Neha needs the final quantity today'],
      decisions: ['Ship in one consignment'],
      transcript: [
        TranscriptLine(
          speakerId: 'neha',
          at: const Duration(seconds: 8),
          text: 'Can I get the final quantity for Acme by evening?',
        ),
        TranscriptLine(speakerId: 'me', at: const Duration(seconds: 20), text: 'Yes, I\'ll confirm after the client call.'),
      ],
    );

    final supplier = Conversation(
      id: 'c_supplier',
      title: 'Supplier call – Vikram Rao',
      mode: Mode.business,
      startedAt: supplierStart,
      length: const Duration(minutes: 18),
      language: 'Hinglish',
      peopleIds: ['vikram', 'me'],
      keyPoints: ['Cartons for 50 units ready by Friday', 'Rate unchanged at ₹38 per carton'],
      decisions: ['Order 60 cartons to keep spares'],
      transcript: [
        TranscriptLine(speakerId: 'vikram', at: const Duration(seconds: 15), text: 'Friday tak 60 cartons ready ho jayenge.'),
      ],
    );

    final tasks = [
      TaskItem(
        id: 't1',
        title: 'Send revised proposal to Rahul',
        due: tomorrow11,
        reminder: true,
        conversationId: clientCall.id,
        sourceAt: const Duration(minutes: 1, seconds: 5),
      ),
      TaskItem(
        id: 't2',
        title: 'Raise GST invoice once Priya shares details',
        due: inTwoDays,
        conversationId: clientCall.id,
        sourceAt: const Duration(minutes: 2, seconds: 14),
      ),
      TaskItem(
        id: 't3',
        title: 'Next call with Rahul',
        due: nextMonday11,
        reminder: true,
        conversationId: clientCall.id,
        sourceAt: const Duration(minutes: 3, seconds: 2),
      ),
      TaskItem(
        id: 't4',
        title: 'Confirm 50 units at ₹2,400',
        done: true,
        conversationId: clientCall.id,
        sourceAt: const Duration(seconds: 12),
      ),
      TaskItem(
        id: 't5',
        title: 'Send final Acme quantity to Neha',
        due: today6pm,
        conversationId: standup.id,
        sourceAt: const Duration(seconds: 20),
      ),
    ];

    return SampleData._([me, rahul, priya, neha, vikram], [clientCall, standup, supplier], tasks);
  }
}
