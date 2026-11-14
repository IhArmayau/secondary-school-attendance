class Student {
  String id;
  String admissionNo;
  String name;
  String studentClass;
  String gender;
  String parentPhone;
  String passportUrl;
  String classTeacherComment;
  String principalComment;

  Student({
    required this.id,
    required this.admissionNo,
    required this.name,
    required this.studentClass,
    required this.gender,
    required this.parentPhone,
    this.passportUrl = '',
    this.classTeacherComment = '',
    this.principalComment = '',
  });

  Map<String, dynamic> toMap() => {
        'admissionNo': admissionNo,
        'name': name,
        'studentClass': studentClass,
        'gender': gender,
        'parentPhone': parentPhone,
        'passportUrl': passportUrl,
        'classTeacherComment': classTeacherComment,
        'principalComment': principalComment,
      };

  factory Student.fromMap(String id, Map<String, dynamic> map) => Student(
        id: id,
        admissionNo: map['admissionNo'] ?? '',
        name: map['name'] ?? '',
        studentClass: map['studentClass'] ?? 'SS 1',
        gender: map['gender'] ?? 'Male',
        parentPhone: map['parentPhone'] ?? '',
        passportUrl: map['passportUrl'] ?? '',
        classTeacherComment: map['classTeacherComment'] ?? '',
        principalComment: map['principalComment'] ?? '',
      );
}

